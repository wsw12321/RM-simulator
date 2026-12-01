"""Guard the compiled Android orientation check against missing or decoy entries."""
from pathlib import Path
import sys
import unittest
from xml.etree import ElementTree as ET

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from check_android_launcher import verify

FILTER = '<intent-filter><action a:name="android.intent.action.MAIN"/><category a:name="android.intent.category.LAUNCHER"/></intent-filter>'

def manifest(contents):
    return ET.fromstring('<manifest xmlns:a="http://schemas.android.com/apk/res/android"><application>' + contents + '</application></manifest>')

class AndroidLauncherTests(unittest.TestCase):
    def test_activity_and_alias(self):
        verify(manifest('<activity a:name="Game" a:screenOrientation="landscape">' + FILTER + '</activity>'))
        verify(manifest('<activity a:name="Game" a:screenOrientation="0x00000000">' + FILTER + '</activity>'))
        verify(manifest('<activity a:name="Game" a:screenOrientation="0"/><activity-alias a:targetActivity="Game">' + FILTER + '</activity-alias>'))

    def test_portrait_and_missing_launcher(self):
        for text in ['<activity a:name="Game" a:screenOrientation="landscape"/>',
                     '<activity a:name="Game" a:screenOrientation="portrait">' + FILTER + '</activity>',
                     '<activity a:name="Other" a:screenOrientation="landscape"/><activity-alias a:targetActivity="Missing">' + FILTER + '</activity-alias>']:
            with self.subTest(text=text), self.assertRaises(ValueError):
                verify(manifest(text))
