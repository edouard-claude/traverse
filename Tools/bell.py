import wave, struct, math

with wave.open("App/bell.wav", "wb") as w:
    w.setparams((1, 2, 44100, 0, "NONE", "NONE"))
    for i in range(64000):
        t = i / 44100
        v = sum(
            amp * math.sin(2 * math.pi * f * s) * math.exp(-dec * s) * min(1, s * 600)
            for s in (t, t - 0.265)
            if s >= 0
            for f, amp, dec in [
                (1558, 0.39, 4),
                (1571, 0.18, 5),
                (3129, 0.13, 7),
                (4225, 0.16, 11),
                (5982, 0.09, 17),
            ]
        )
        w.writeframesraw(struct.pack("<h", int(30000 * v)))
