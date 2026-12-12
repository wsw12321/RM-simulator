"""Vehicle garage: built-in default vehicles plus vehicles saved on this machine.

A vehicle is an rmuc-vehicle.v1 document. The native engine is the only
validator (range table and consistency rules live in vehicle.cpp); this module
stores normalised documents, names them and reports their content hash.

Saved vehicles live as one JSON file each under <data dir>/vehicles/, outside
version control, so they survive server restarts and updates of the checkout.
"""
import copy
import hashlib
import json
import os
import re
import secrets
import tempfile
import threading
import time
from collections import OrderedDict
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILTIN_DIR = ROOT / 'field_sim/vehicles'
ENTRY_FORMAT = 'rmuc-garage-entry.v1'
DEFAULT_VEHICLE = 'builtin:infantry_mecanum'
MAX_SAVED = 200
MAX_FILE_BYTES = 64 * 1024
MAX_CACHED = MAX_SAVED + 16
SAVED_ID = re.compile(r'garage:[0-9a-f]{12}')
BUILTIN_ID = re.compile(r'builtin:[a-z0-9_]{1,40}')
SAVED_AT = re.compile(r'[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z')


class GarageError(ValueError):
    """A garage request that was refused; nothing was changed."""


def _unique_object(pairs):
    values = {}
    for key, value in pairs:
        if key in values:
            raise GarageError(f'duplicate field {key!r}')
        values[key] = value
    return values


def _saved_timestamp(value):
    if value is None:
        return None
    if not isinstance(value, str) or not SAVED_AT.fullmatch(value):
        raise GarageError('saved_at must be a UTC timestamp')
    try:
        datetime.fromisoformat(value[:-1])
    except ValueError:
        raise GarageError('saved_at must be a UTC timestamp') from None
    return value


def data_dir():
    return Path(os.environ.get('RMUC_DATA_DIR') or ROOT / 'user_data')


def vehicle_hash(vehicle):
    """SHA-256 of the normalised document in canonical JSON."""
    return hashlib.sha256(json.dumps(vehicle, sort_keys=True, separators=(',', ':'), ensure_ascii=False).encode()).hexdigest()


class Garage:
    def __init__(self, check, directory=None):
        """check(vehicle) -> {'vehicle': normalised, 'attributes': [...]} or raises ValueError."""
        self._check = check
        self._dir = Path(directory) if directory is not None else data_dir() / 'vehicles'
        self._lock = threading.RLock()
        self._cache = OrderedDict()  # (raw bytes hash, expected saved ID) -> checked entry or error text

    # ---- reading
    def _checked(self, vehicle):
        try:
            out = self._check(vehicle)
        except ValueError as exc:
            raise GarageError(str(exc)) from None
        return out['vehicle'], out['attributes']

    def _load(self, path, saved_id=None):
        try:
            if not path.is_file():
                return 'file is missing or unreadable'
            with path.open('rb') as f:
                raw = f.read(MAX_FILE_BYTES + 1)
        except OSError as exc:
            return f'file could not be read: {exc.strerror or type(exc).__name__}'
        if len(raw) > MAX_FILE_BYTES:
            return 'file is too large'

        key = (hashlib.sha256(raw).hexdigest(), saved_id)
        if key in self._cache:
            self._cache.move_to_end(key)
            return self._cache[key]
        try:
            doc = json.loads(raw, object_pairs_hook=_unique_object)
            saved_at = None
            if saved_id is not None:
                if not isinstance(doc, dict) or doc.get('entry_format') != ENTRY_FORMAT or 'vehicle' not in doc:
                    raise GarageError('not a garage entry')
                if doc.get('id', saved_id) != saved_id:
                    raise GarageError('saved id does not match its filename')
                saved_at = _saved_timestamp(doc.get('saved_at'))
                doc = doc['vehicle']
            vehicle, attributes = self._checked(doc)
            entry = {'vehicle': vehicle, 'attributes': attributes, 'hash': vehicle_hash(vehicle), 'saved_at': saved_at}
        except (ValueError, RecursionError) as exc:
            entry = str(exc) or 'unreadable file'
        self._cache[key] = entry
        if len(self._cache) > MAX_CACHED:
            self._cache.popitem(last=False)
        return entry

    def _entry(self, path, vehicle_id, readonly):
        item = self._load(path, None if readonly else vehicle_id)
        if isinstance(item, str):
            if readonly:
                raise RuntimeError(f'Built-in vehicle {path.name} is invalid: {item}')
            return {'id': vehicle_id, 'readonly': False, 'invalid': item}
        return {'id': vehicle_id, 'readonly': readonly, **item}

    def _entries(self):
        out = [self._entry(path, f'builtin:{path.stem}', True) for path in sorted(BUILTIN_DIR.glob('*.json'))]
        saved = []
        for path in self._dir.glob('*.json'):
            vid = f'garage:{path.stem}'
            if SAVED_ID.fullmatch(vid) and not path.is_dir():
                saved.append(self._entry(path, vid, False))
        saved.sort(key=lambda e: (e.get('saved_at') or '', e['id']))
        return out + saved

    @staticmethod
    def _summary(entry):
        if 'invalid' in entry:
            return {'id': entry['id'], 'readonly': False, 'invalid': entry['invalid']}
        v = entry['vehicle']
        return {'id': entry['id'], 'readonly': entry['readonly'], 'name': v['name'], 'class': v['class'], 'notes': v['notes'],
                'hash': entry['hash'], 'saved_at': entry['saved_at'], 'attributes': copy.deepcopy(entry['attributes'][0])}

    def list(self):
        with self._lock:
            return {'default': DEFAULT_VEHICLE, 'vehicles': [self._summary(e) for e in self._entries()]}

    def get(self, vehicle_id):
        if not isinstance(vehicle_id, str) or not (SAVED_ID.fullmatch(vehicle_id) or BUILTIN_ID.fullmatch(vehicle_id)):
            raise GarageError('Unknown vehicle id.')
        readonly = vehicle_id.startswith('builtin:')
        base = BUILTIN_DIR if readonly else self._dir
        path = base / f'{vehicle_id.split(":", 1)[1]}.json'
        with self._lock:
            if not path.is_file():
                raise GarageError(f'Vehicle {vehicle_id} does not exist.')
            entry = self._entry(path, vehicle_id, readonly)
            if 'invalid' in entry:
                raise GarageError(f'Saved vehicle {vehicle_id} is no longer valid: {entry["invalid"]}')
            return copy.deepcopy(entry)  # callers can edit their drafts without changing the cache

    def check(self, vehicle):
        vehicle, attributes = self._checked(vehicle)
        return {'vehicle': vehicle, 'hash': vehicle_hash(vehicle), 'attributes': attributes}

    # ---- writing
    def save(self, vehicle, vehicle_id=None):
        """Create (vehicle_id None) or overwrite a saved vehicle. Built-in vehicles are read-only."""
        if vehicle_id is not None and not (isinstance(vehicle_id, str) and SAVED_ID.fullmatch(vehicle_id)):
            raise GarageError('Only saved vehicles (garage:…) can be overwritten; save built-in ones as a new vehicle.')
        vehicle, attributes = self._checked(vehicle)
        with self._lock:
            entries = self._entries()
            saved_ids = {e['id'] for e in entries if not e['readonly']}
            if vehicle_id is None:
                if len(saved_ids) >= MAX_SAVED:
                    raise GarageError(f'The garage holds at most {MAX_SAVED} saved vehicles.')
                for _ in range(10):
                    vehicle_id = f'garage:{secrets.token_hex(6)}'
                    if vehicle_id not in saved_ids:
                        break
                else:
                    raise GarageError('Could not assign a new vehicle id.')
            elif vehicle_id not in saved_ids:
                raise GarageError(f'Vehicle {vehicle_id} does not exist.')
            for e in entries:
                if e['id'] != vehicle_id and 'vehicle' in e and e['vehicle']['name'] == vehicle['name']:
                    raise GarageError(f'Another vehicle is already called {vehicle["name"]!r}; choose a different name.')
            entry = {'entry_format': ENTRY_FORMAT, 'id': vehicle_id,
                     'saved_at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()), 'vehicle': vehicle}
            self._dir.mkdir(parents=True, exist_ok=True)
            path = self._dir / f'{vehicle_id.split(":", 1)[1]}.json'
            tmp = None
            try:
                with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', newline='\n',
                                                 prefix=f'.{path.stem}.', suffix='.tmp', dir=self._dir, delete=False) as f:
                    tmp = Path(f.name)
                    json.dump(entry, f, ensure_ascii=False, indent=1)
                    f.write('\n')
                os.replace(tmp, path)
            finally:
                if tmp is not None:
                    tmp.unlink(missing_ok=True)
            return {'id': vehicle_id, 'readonly': False, 'vehicle': vehicle, 'hash': vehicle_hash(vehicle),
                    'saved_at': entry['saved_at'], 'attributes': attributes}

    def delete(self, vehicle_id):
        if not isinstance(vehicle_id, str) or not SAVED_ID.fullmatch(vehicle_id):
            raise GarageError('Only saved vehicles (garage:…) can be deleted.')
        with self._lock:
            path = self._dir / f'{vehicle_id.split(":", 1)[1]}.json'
            if not path.is_file():
                raise GarageError(f'Vehicle {vehicle_id} does not exist.')
            path.unlink()
        return {'deleted': vehicle_id}
