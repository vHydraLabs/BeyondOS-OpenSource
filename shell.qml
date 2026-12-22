import QtQuick
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell

WaylandCompositor {
    id: comp
    socketName: "beyondos-0"

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => {
            win.addSurface(xdgSurface)
            toplevel.sendFullscreen(Qt.size(win.width, win.height - 66))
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
                        onTriggered: if (parent.shellSurface && parent.shellSurface.toplevel)
                            parent.shellSurface.toplevel.sendFullscreen(Qt.size(win.width, win.height - 66))
                    }
                }
            }
        }
    }
}
