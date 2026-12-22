import QtQuick

QtObject {
    id: job
    property int ticket: 0
    property string action: ""
    property string status: ""
    readonly property bool busy: ticket > 0
    signal done(var result)
    signal error(string message)
    signal partial(string text)
    function start(operation, parameters) {
        if (busy) return
        action = operation
        status = "En espera…"
        ticket = jobs.submit(action, parameters || {})
        if (!ticket) {
            status = "No se pudo iniciar la tarea. Vuelve a intentarlo."
            error(status)
        }
    }
    function cancel() { if (busy) jobs.cancel(ticket) }
    function finish() { if (busy) jobs.finish(ticket) }
    property Connections updates: Connections {
        target: jobs
        function onProgress(key, text) { if (key === job.ticket) job.status = Theme.tr(text) }
        function onPartial(key, text) { if (key === job.ticket) job.partial(text) }
        function onCompleted(key, operation, result) {
            if (key !== job.ticket) return
            job.ticket = 0
            job.status = Theme.tr(result.message || "")
            job.done(result)
        }
        function onFailed(key, message) {
            if (key !== job.ticket) return
            job.ticket = 0
            job.status = Theme.tr(message)
            job.error(Theme.tr(message))
        }
    }
    Component.onDestruction: if (busy) cancel()
}
