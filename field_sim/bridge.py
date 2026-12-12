"""Local bridge for the field_sim native engine.

The C++ process is the only authority. This module starts it, checks that the
binary matches the checked-in sources and field data, validates the session
shape (the engine validates everything else again), and swaps in a new run only
after a candidate process accepted it.
"""
import copy
import json
import re
import secrets
import threading
from pathlib import Path

from native_pipe import NativePipe, executable
from field_sim.garage import DEFAULT_VEHICLE, Garage, GarageError

ROOT = Path(__file__).resolve().parents[1]
BINARY = ROOT / 'build/rmuc_field'
FIELD_ID = 'rmuc2027_v1'
FIELD_DIR = ROOT / 'field_sim/field' / FIELD_ID
PROFILE = 'rmuc2027-field-sim-v1'
TICK_HZ = 100
MAX_ROBOTS = 8
MAX_STEP_TICKS = 200
ID_PATTERN = re.compile(r'[A-Za-z0-9_-]{1,16}')
SESSION_ID_PATTERN = re.compile(r'[0-9a-f]{32}')
UNSPECIFIED = object()
TIMEOUT = 'Field engine timed out; the run was discarded.'
DEFAULT_SESSION = {'robots': [{'id': 'R1', 'team': 'red', 'vehicle': DEFAULT_VEHICLE}, {'id': 'R2', 'team': 'red', 'vehicle': DEFAULT_VEHICLE},
                              {'id': 'B1', 'team': 'blue', 'vehicle': DEFAULT_VEHICLE}, {'id': 'B2', 'team': 'blue', 'vehicle': DEFAULT_VEHICLE}]}


class FieldError(ValueError):
    """A request the bridge or the engine rejected; the current run is unchanged."""


class FieldSessionChanged(FieldError):
    """The client should read the new session before submitting another step."""

    resync_required = True


def build_id():
    import runpy
    return runpy.run_path(str(ROOT / 'field_sim/build_id.py'))['build_id']()


def field_document():
    return json.loads((FIELD_DIR / 'field.json').read_text(encoding='utf-8'))


def terrain_bytes():
    return (FIELD_DIR / 'terrain.bin').read_bytes()


def validate_session(data):
    if not isinstance(data, dict) or set(data) != {'robots'}:
        raise FieldError('A session needs exactly the key "robots".')
    robots = data['robots']
    if not isinstance(robots, list) or not 1 <= len(robots) <= MAX_ROBOTS:
        raise FieldError(f'A session has 1..{MAX_ROBOTS} robots.')
    seen, out = set(), []
    per_team = {'red': 0, 'blue': 0}
    for robot in robots:
        if not isinstance(robot, dict) or not {'id', 'team'} <= set(robot) <= {'id', 'team', 'vehicle'}:
            raise FieldError('A robot needs "id" and "team", and may name a "vehicle".')
        vehicle = robot.get('vehicle', DEFAULT_VEHICLE)
        if not isinstance(vehicle, str) or len(vehicle) > 64:
            raise FieldError('A robot vehicle is a garage vehicle id.')
        if not isinstance(robot['id'], str) or not ID_PATTERN.fullmatch(robot['id']):
            raise FieldError('A robot id is 1..16 letters, digits, "_" or "-".')
        if not isinstance(robot['team'], str) or robot['team'] not in per_team:
            raise FieldError('A robot team is "red" or "blue".')
        if robot['id'] in seen:
            raise FieldError(f'Duplicate robot id {robot["id"]!r}.')
        seen.add(robot['id'])
        per_team[robot['team']] += 1
        if per_team[robot['team']] > 4:
            raise FieldError('At most four robots per team (four start poses).')
        out.append({'id': robot['id'], 'team': robot['team'], 'vehicle': vehicle})
    return {'robots': out}


class _Engine(NativePipe):
    def __init__(self):
        if not executable(BINARY).is_file():
            raise RuntimeError('Field engine is not built. Run bash tools/build.sh (Windows: py tools/native_build.py).')
        super().__init__(BINARY, 4_000_000)

    def call(self, request, seconds=10):
        if self.proc.poll() is not None:
            raise RuntimeError('Field engine stopped; reset the field session.')
        line = self.exchange((json.dumps(request, separators=(',', ':')) + '\n').encode(), seconds,
                             write_timeout=TIMEOUT, read_timeout=TIMEOUT,
                             stopped='Field engine returned no response.', oversize='Field engine response exceeded its size bound.')
        value = json.loads(line)
        if 'error' in value:
            raise FieldError(value['error'])
        return value


class FieldSim:
    """One field session. All public methods are serialised by an internal lock."""

    def __init__(self, garage_dir=None):
        self._lock = threading.RLock()
        self._engine = None
        self._session = None
        self._session_id = None
        self._closed = False
        self._build = build_id()
        self._field = field_document()
        self._tools = None          # a second engine process for stateless vehicle checks
        self._tools_lock = threading.Lock()
        self.garage = Garage(self._check_vehicle, garage_dir)
        try:
            self.reset(DEFAULT_SESSION)
        except BaseException:
            self.close()
            raise

    def _open_engine(self):
        engine = _Engine()
        try:
            if engine.call({'cmd': 'meta'})['build'] != self._build:
                raise RuntimeError('Field engine binary is stale. Run bash tools/build.sh and restart the server.')
        except BaseException:
            engine.close()
            raise
        return engine

    def _tool(self, request):
        with self._tools_lock:
            if self._closed:
                raise RuntimeError('Field session is closed.')
            if self._tools is not None and self._tools.proc.poll() is not None:
                self._tools.close()
                self._tools = None
            if self._tools is None:
                self._tools = self._open_engine()
            try:
                return self._tools.call(request)
            except FieldError:
                raise
            except Exception:
                self._tools.close()
                self._tools = None
                raise

    def _check_vehicle(self, vehicle):
        out = self._tool({'cmd': 'vehicle_check', 'vehicle': vehicle})
        return {'vehicle': out['vehicle'], 'attributes': out['attributes']}

    def vehicle_schema(self):
        labels = json.loads((ROOT / 'field_sim/vehicle_labels.json').read_text(encoding='utf-8'))
        return {'schema': self._tool({'cmd': 'vehicle_schema'})['schema'], 'labels': labels}

    def close(self):
        with self._lock:
            self._closed = True
            if self._engine is not None:
                self._engine.close()
                self._engine = None
        with self._tools_lock:
            if self._tools is not None:
                self._tools.close()
                self._tools = None

    def meta(self):
        with self._lock:
            return {'profile': PROFILE, 'build': self._build, 'tick_hz': TICK_HZ, 'max_robots': MAX_ROBOTS,
                    'max_step_ticks': MAX_STEP_TICKS, 'field': copy.deepcopy(self._field),
                    'session': copy.deepcopy(self._session), 'session_id': self._session_id,
                    'state': None if self._engine is None else self.state(),
                    'default_session': copy.deepcopy(DEFAULT_SESSION)}

    def reset(self, session):
        return self.reset_with_session(session)['state']

    def reset_with_session(self, session):
        session = validate_session(session)
        with self._lock:
            if self._closed:
                raise RuntimeError('Field session is closed.')
            robots = []
            entries = {}
            for robot in session['robots']:
                vehicle_id = robot['vehicle']
                if vehicle_id not in entries:
                    try:
                        entries[vehicle_id] = self.garage.get(vehicle_id)
                    except GarageError as exc:
                        raise FieldError(f'Robot {robot["id"]}: {exc}') from None
                entry = entries[vehicle_id]
                robot['vehicle_name'], robot['vehicle_hash'] = entry['vehicle']['name'], entry['hash']
                robots.append({'id': robot['id'], 'team': robot['team'], 'vehicle': entry['vehicle']})
            candidate = self._open_engine()
            try:
                state = candidate.call({'cmd': 'init', 'field': str(FIELD_DIR), 'robots': robots})['state']
                session_id = secrets.token_hex(16)
            except BaseException:
                candidate.close()
                raise
            previous, self._engine = self._engine, candidate
            self._session, self._session_id = session, session_id
            if previous is not None:
                previous.close()
            return {'session': copy.deepcopy(session), 'session_id': session_id, 'state': state}

    def _call(self, request):
        with self._lock:
            if self._engine is None:
                raise RuntimeError('Field engine stopped; reset the field session.')
            try:
                return self._engine.call(request)
            except FieldError:
                raise
            except Exception:
                # timeout, crash or protocol damage: the run cannot be trusted any more
                self._engine.close()
                self._engine = None
                raise

    def state(self):
        return self._call({'cmd': 'state'})['state']

    def step(self, ticks, commands, session_id=UNSPECIFIED):
        if isinstance(ticks, bool) or not isinstance(ticks, int) or not 1 <= ticks <= MAX_STEP_TICKS:
            raise FieldError(f'ticks must be an integer 1..{MAX_STEP_TICKS}.')
        if not isinstance(commands, dict):
            raise FieldError('commands must be an object keyed by robot id.')
        if session_id is not UNSPECIFIED and (
                not isinstance(session_id, str) or SESSION_ID_PATTERN.fullmatch(session_id) is None):
            raise FieldError('session_id must be a valid field session identifier.')
        with self._lock:
            if session_id is not UNSPECIFIED and session_id != self._session_id:
                raise FieldSessionChanged('Field session changed. Refresh the field before advancing it.')
            return self._call({'cmd': 'step', 'ticks': ticks, 'commands': commands})['state']

    def probe(self, x, y):
        for value in (x, y):
            if isinstance(value, bool) or not isinstance(value, (int, float)) or not -1000 < value < 1000:
                raise FieldError('probe needs finite x and y in metres.')
        out = self._call({'cmd': 'probe', 'x': x, 'y': y})
        out.pop('ok', None)
        return out
