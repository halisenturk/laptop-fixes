"""A fake UPower (`up`) and a fake KDE screen locker (`kde`) on a private D-Bus. Needs PyGObject."""
import os
import sys
import warnings

from gi.repository import Gio, GLib

warnings.simplefilter("ignore", DeprecationWarning)
folder, role = sys.argv[1:]
bus = Gio.bus_get_sync(Gio.BusType.SESSION)


def publish(path, name, xml, on_call=None):
    info = Gio.DBusNodeInfo.new_for_xml(f"<node><interface name='{xml[0]}'>{xml[1]}</interface></node>")
    bus.register_object(path, info.interfaces[0], on_call, None, None)
    Gio.bus_own_name_on_connection(bus, name, Gio.BusNameOwnerFlags.NONE, None, None)


def configured(*args):
    with open(f"{folder}/configured", "a") as f:
        f.write("x\n")
    args[-1].return_value(None)


def power_event():
    if os.path.exists(f"{folder}/event"):
        os.unlink(f"{folder}/event")
        change = GLib.Variant("(sa{sv}as)", ("org.freedesktop.UPower", {"OnBattery": GLib.Variant("b", True)}, []))
        bus.emit_signal(None, "/org/freedesktop/UPower", "org.freedesktop.DBus.Properties", "PropertiesChanged", change)
    return True


if role == "kde":
    publish("/ScreenSaver", "org.freedesktop.ScreenSaver", ("org.kde.screensaver", "<method name='configure'/>"), configured)
else:
    publish("/org/freedesktop/UPower", "org.freedesktop.UPower", ("org.freedesktop.UPower", ""))
    GLib.timeout_add(50, power_event)
GLib.MainLoop().run()
