#!/usr/bin/python3
"""One local request to KWin; no background service or network listener."""
import fcntl
import json
import os
from pathlib import Path
import sys
import tempfile
import uuid

from gi.repository import Gio, GLib

IFACE = 'org.kde.kwin.Scripting'
CALLBACK = 'org.tcv.Panel1'
XML = f'<node><interface name="{CALLBACK}"><method name="Result"><arg type="s" direction="in"/></method></interface></node>'


class RequestError(Exception):
    pass


def query(rect, select, batch):
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)

    def call(service, path, iface, method, signature='()', args=(), limit=1800):
        return bus.call_sync(service, path, iface, method, GLib.Variant(signature, args),
                             None, Gio.DBusCallFlags.NO_AUTO_START, limit, None).unpack()

    (kwin,) = call('org.freedesktop.DBus', '/org/freedesktop/DBus',
                   'org.freedesktop.DBus', 'GetNameOwner', '(s)', ('org.kde.KWin',))
    loop = GLib.MainLoop()
    result = None

    def receive(conn, sender, path, iface, method, params, invocation):
        nonlocal result
        if sender != kwin:
            invocation.return_dbus_error('org.tcv.Rejected', 'Sender is not KWin')
            return
        result = json.loads(params.unpack()[0])
        invocation.return_value(None)
        loop.quit()

    node = Gio.DBusNodeInfo.new_for_xml(XML)
    reg = bus.register_object('/TCV', node.interfaces[0], receive, None, None)
    if not reg:
        raise RequestError('err_receiver')
    name = 'tcv-panel-request-' + uuid.uuid4().hex
    runtime = Path(os.environ['XDG_RUNTIME_DIR'])
    with (runtime / 'tcv-panel.lock').open('a') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RequestError('err_busy') from None
        with tempfile.TemporaryDirectory(prefix='tcv-panel-', dir=runtime) as temp:
            source = Path(temp) / 'request.js'
            request = {'rect': rect, 'select': select, 'batch': batch, 'reply': bus.get_unique_name()}
            action = Path(__file__).with_name('action.js').read_text()
            source.write_text('const request = ' + json.dumps(request) + ';\n' + action)
            # KWin 6.7 derives the object ID from script count; avoid invoking an
            # older object if the resulting slot is already occupied.
            def script_paths():
                import xml.etree.ElementTree as ET
                (xml,) = call(kwin, '/Scripting', 'org.freedesktop.DBus.Introspectable', 'Introspect')
                return {n.attrib['name'] for n in ET.fromstring(xml).findall('node')}

            old_paths = script_paths()
            loaded = False
            attempted = False
            source_id = None
            try:
                attempted = True
                (sid,) = call(kwin, '/Scripting', IFACE, 'loadScript', '(ss)', (str(source), name))
                if sid < 0:
                    raise RequestError('err_load')
                loaded = True
                obj = 'Script' + str(sid)
                if obj in old_paths or obj not in script_paths():
                    raise RequestError('err_route')
                call(kwin, '/Scripting/' + obj, 'org.kde.kwin.Script', 'run')

                def timeout():
                    nonlocal source_id
                    source_id = None
                    loop.quit()
                    return GLib.SOURCE_REMOVE

                source_id = GLib.timeout_add(2200, timeout)
                loop.run()
                if result is None:
                    raise RequestError('err_timeout')
                return result
            finally:
                if source_id is not None:
                    GLib.source_remove(source_id)
                if attempted:
                    try:
                        (removed,) = call(kwin, '/Scripting', IFACE, 'unloadScript', '(s)', (name,))
                        if loaded and not removed:
                            print('La acción temporal ya no estaba cargada.', file=sys.stderr)
                    except GLib.Error as exc:
                        print(f'No se confirmó la limpieza de la acción temporal: {exc}', file=sys.stderr)
                bus.unregister_object(reg)


def main():
    try:
        data = json.loads(sys.argv[1])
        rect = data['rect']
        if len(rect) != 4 or any(type(i) is not int for i in rect) or min(rect[2:]) <= 0:
            raise RequestError('err_geometry')
        select = data.get('select')
        if select is not None and (set(select) != {'id', 'from', 'to'} or
                                   any(not isinstance(v, str) or not v for v in select.values())):
            raise RequestError('err_selection')
        batch = data.get('batch')
        if batch is not None:
            if (select is not None or not isinstance(batch, dict) or
                    set(batch) != {'from', 'to', 'topology', 'ids'} or
                    any(not isinstance(batch[k], str) or not batch[k] for k in ('from', 'to', 'topology')) or
                    not isinstance(batch['ids'], list) or not batch['ids'] or
                    any(not isinstance(v, str) or not v for v in batch['ids']) or
                    len(set(batch['ids'])) != len(batch['ids'])):
                raise RequestError('err_selection')
        result = query(rect, select, batch)
    except RequestError as exc:
        result = {'ok': False, 'error': str(exc)}
    except (GLib.Error, OSError, RuntimeError, ValueError, KeyError, IndexError, TypeError) as exc:
        print(str(exc), file=sys.stderr)
        result = {'ok': False, 'error': 'err_helper'}
    print(json.dumps(result, ensure_ascii=False))


if __name__ == '__main__':
    main()
