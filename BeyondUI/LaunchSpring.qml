import QtQuick

// Unit travel: 0 is the icon, 1 is the open window. Times are in seconds.
// Closed form of an underdamped oscillator, sampled by Qt's animation clock.
QtObject {
    id: motion
    property real travel: 0
    property real speed: 0
    property real target: 0
    property real initial: 0
    property real sine: 0
    property real decay: 14
    property real frequency: 11
    property real elapsed: 0
    // 0.5 is the original feel; 1 bounces more. calm removes the overshoot.
    property real bounce: 0.5
    property bool calm: false
    property real startDrag: 1
    property real lift: 0
    property real startLift: 0
    property real initialLift: 0
    property real liftSpeed: 0
    property real liftSlope: 0
    readonly property bool moving: ticker.running

    // Salta a una posición sin animar (cambio de app: ya entró deslizando).
    function jump(value) {
        ticker.stop()
        travel = target = value
        speed = lift = liftSpeed = 0
    }
    function grab() {
        ticker.stop()
        startDrag = travel
        startLift = lift
        speed = 0
        liftSpeed = 0
    }
    function follow(fraction, velocity) {
        travel = startDrag * (1 - 0.60 * fraction)
        speed = -0.60 * startDrag * velocity
        lift = startLift + startDrag * fraction
        liftSpeed = startDrag * velocity
    }
    function settle(destination) {
        ticker.stop()
        target = destination
        initial = travel - target
        if (Math.abs(initial) < 0.0001 && Math.abs(speed) < 0.01 && lift < 0.0001) {
            travel = target
            speed = 0
            lift = 0
            liftSpeed = 0
            return
        }
        const impulse = Math.min(1, Math.abs(speed) / 4)
        decay = ((target ? 11 : 9.5) + 3.8 * impulse) * (calm ? 1.9 : 1 + 0.4 * (0.5 - bounce))
        frequency = (target ? 9 : 6.8) + 4.8 * impulse
        sine = (speed + decay * initial) / frequency
        initialLift = lift
        liftSlope = liftSpeed + 2 * decay * lift
        ticker.duration = Math.round(1000 * 7.1 / decay)
        ticker.restart()
    }
    onElapsedChanged: {
        const e = Math.exp(-decay * elapsed)
        const a = frequency * elapsed
        const c = Math.cos(a), s = Math.sin(a)
        const delta = e * (initial * c + sine * s)
        travel = target + delta
        speed = e * frequency * (sine * c - initial * s) - decay * delta
        // The upward pull of the finger dissipates before the icon lands.
        lift = Math.max(0, e * e * (initialLift + elapsed * liftSlope))
        liftSpeed = e * e * liftSlope - 2 * decay * lift
    }
    readonly property NumberAnimation ticker: NumberAnimation {
        target: motion; property: "elapsed"
        from: 0; to: duration / 1000
        onFinished: { motion.travel = motion.target; motion.speed = 0; motion.lift = 0; motion.liftSpeed = 0 }
    }
}
