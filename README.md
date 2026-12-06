# Bring Here

Bring an existing window to the screen where you open the widget. Put it in a Plasma panel and use it from the destination screen, even when that screen has no open windows.

- **Windows:** search by window title or source display and bring a selected window here.
- **By monitor:** move eligible windows from one source display to this screen. The grouped action does not restore or focus minimized windows.
- English interface with Spanish translation.

Bring Here moves existing windows inside the same KWin session. It does not launch applications, provide remote access, mirror displays, or move windows across login sessions. No Sunshine or TCV setup is required.

## Requirements and scope

- KDE Plasma 6 with KWin on Wayland. The original 0.4.2 package was tested on Plasma/KWin 6.7.5 on Nobara Linux; compatibility with other versions or distributions is not established.
- System Python 3 at `/usr/bin/python3`, with PyGObject and the Gio and GLib introspection libraries. The helper uses the local session D-Bus to ask KWin to move windows. It does not install a daemon or listen on the network.
- Add the widget to a **panel** on the destination screen. This beta is intended for panel use, not a desktop widget. KWin needs to expose its scripting interface on the session bus.

## Install and remove

On the target Plasma desktop, download `bring-here-0.4.2.plasmoid` from this repository's Releases page. Enter Plasma edit mode, open **Add Widgets** and use the option to install a widget from a local file. Add **Bring Here** to the destination panel. No administrator privileges are needed. If the same package ID is already installed, keep the previous package as a backup before replacing it.

To stop using it, remove its instance from the panel in edit mode. To uninstall the user package, remove the widget from the widget list or run this from a terminal on the same Plasma desktop as the installing user:

```sh
kpackagetool6 --type Plasma/Applet --remove io.github.aerare.bringhere
```

## Build from source

In a terminal at the root of this repository, run:

```sh
python3 build.py
```

The resulting package is `dist/bring-here-0.4.2.plasmoid`. The build includes the checked-in Spanish `.mo` catalog unchanged. `po/es.po` was recovered from that catalog. If you edit the translation, regenerate the catalog before building. In the same terminal at the repository root, with GNU gettext installed:

```sh
msgfmt --check -o package/contents/locale/es/LC_MESSAGES/plasma_applet_io.github.aerare.bringhere.mo po/es.po
python3 build.py
```

## Feedback

Please include your distribution, Plasma/KWin versions, Wayland or X11, and the window and display arrangement needed to reproduce the issue. Do not post private window titles, screenshots with sensitive content, or full session logs.

## AI assistance

AI assisted with implementation, packaging, and documentation. Hands-on testing of the original widget was performed by the maintainer. This release candidate preserves the original executable files and compiled translation; it adds licensing metadata and a source distribution.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
