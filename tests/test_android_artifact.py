import io
from pathlib import Path
import sys
import unittest
import zipfile
from xml.etree import ElementTree as ET

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_android_artifact as artifact

SIG = "Verifies\nVerified using v2 scheme (APK Signature Scheme v2): true\n"
ELF = b"\x7fELF\x02\x01" + bytes(10) + bytes([3, 0, 183, 0])
ENGINE = "lib/arm64-v8a/libgodot_android.so"
XML = ('<manifest package="com.wsw12321.rmsimulator" xmlns:a="http://schemas.android.com/apk/res/android">'
       '<application><activity a:name="Game" a:screenOrientation="landscape"><intent-filter>'
       '<action a:name="android.intent.action.MAIN"/><category a:name="android.intent.category.LAUNCHER"/>'
       '</intent-filter></activity></application></manifest>')

def archive(changes=None):
    stream = io.BytesIO()
    files = {ENGINE: ELF, "assets/project.binary": b"p", "assets/visual/type/OFL.txt": b"license"}
    files.update(changes or {})
    with zipfile.ZipFile(stream, "w") as z:
        for name, value in files.items():
            if value is not None:
                z.writestr(name, value)
    stream.seek(0)
    return stream

class ArtifactTests(unittest.TestCase):
    def test_valid(self):
        artifact.verify(archive(), ET.fromstring(XML), SIG)

    def test_rejects_permission_variants(self):
        for tag in ("uses-permission", "uses-permission-sdk-23", "uses-permission-sdk-m"):
            node = ET.fromstring(XML)
            ET.SubElement(node, tag, {artifact.ANDROID + "name": "android.permission.INTERNET"})
            with self.subTest(tag=tag), self.assertRaisesRegex(ValueError, "permissions changed"):
                artifact.verify(archive(), node, SIG)

    def test_wrong_abi_missing_engine_wrong_elf_or_missing_payload(self):
        for changes in ({"lib/x86_64/extra.so": ELF}, {ENGINE: ELF[:18] + bytes([62, 0])},
                        {ENGINE: b"not ELF"}, {ENGINE: None}, {"assets/project.binary": b""},
                        {"assets/visual/type/OFL.txt": None}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                artifact.verify(archive(changes), ET.fromstring(XML), SIG)

    def test_jar_only_or_false_modern_scheme_rejected(self):
        with self.assertRaisesRegex(ValueError, "v2 or v3"):
            artifact.verify(archive(), ET.fromstring(XML), SIG.replace("true", "false"))

    def test_wrong_package_and_orientation_rejected(self):
        for xml in (XML.replace(artifact.PACKAGE,"wrong.id"), XML.replace("landscape","portrait")):
            with self.subTest(xml=xml), self.assertRaises(ValueError):
                artifact.verify(archive(), ET.fromstring(xml), SIG)
