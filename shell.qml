import QtQuick
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell

WaylandCompositor {
    id: comp
    socketName: "beyondos-0"

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => {
            win.addSurface(xdgSurface)
            if (win.desktopMode) toplevel.sendMaximized(win.clientSize)
            else toplevel.sendFullscreen(win.clientSize)
        }
    }
    XdgDecorationManagerV1 { preferredMode: XdgToplevel.ServerSideDecoration }

    WaylandOutput {
        sizeFollowsWindow: true
        window: BeyondWindow {
            id: win
            surfaceComponent: Component {
                ShellSurfaceItem {
                    shellSurface: parent.client
                    onSurfaceDestroyed: win.forget(parent.position)
                    // GTK puede ignorar la primera solicitud antes de dibujar.
                    Timer {
                        interval: 400
                        running: true
                        onTriggered: if (parent.shellSurface && parent.shellSurface.toplevel && !win.desktopMode)
                            parent.shellSurface.toplevel.sendFullscreen(win.clientSize)
                    }
                }
            }
        }
    }
}
