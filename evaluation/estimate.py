"""Offline calibration experiment, deliberately independent of sandbox physics.

The fit uses only observed positions and a surveyed camera, with a generic
deceleration curve and vertical acceleration prior. Never report in the app
without real calibration, external reference measurements and uncertainty checks.
"""
import math

import numpy as np
from scipy.optimize import least_squares


def estimate(prediction, camera):
    if len(prediction['hits']) != 1:
        return None
    trigger = prediction['impact']
    samples = [(p['t']-trigger, p['x'], p['y']) for p in prediction['frames']
               if p['x'] is not None and 0 <= p['t']-trigger <= .23]
    if len(samples) < 7 or samples[-1][0] < .12:
        return None
    times, u, v = np.array(samples).T
    f, cx, cy = camera['f'], camera['cx'], camera['cy']
    pitch = math.radians(camera['pitch'])
    cs, sn = math.cos(pitch), math.sin(pitch)
    down0 = camera['height'] - .04267/2
    depth0 = down0*sn + camera['distance']*cs
    dx = (prediction['origin'][0]-cx)*depth0/f

    def residual(params):
        vx, vy, vz, latency = params
        t = times + latency
        # Low-order flight approximation over the initial 230 ms only.
        speed = np.linalg.norm(params[:3])
        tau = t - .0025*speed*t*t
        down = down0 - vy*tau + .5*(9.81-.0036*speed*vz)*t*t
        forward = camera['distance'] + vz*tau
        mag = f/(down*sn + forward*cs)
        return np.r_[cx + mag*(dx + vx*tau)-u, cy + mag*(down*cs-forward*sn)-v]

    fit = least_squares(residual, [0, 14, 49, .006],
                        bounds=([-34, 0, 12, 0], [34, 60, 100, .075]),
                        loss='soft_l1', max_nfev=50)
    if not fit.success or np.median(abs(fit.fun))/f > .002:
        return None
    vx, vy, vz, _ = fit.x
    horizontal = math.hypot(vx, vz)
    speed = math.hypot(horizontal, vy)
    # Approximate carry with still air and fixed lift. The actual spin and
    # local wind are unknown. No flight-model parameters are read from labels.
    x = y = 0.
    dt = .01
    for _ in range(1000):
        k = math.hypot(horizontal, vy)
        ax = -k*(.00485*horizontal + .00365*vy)
        ay = k*(.00365*horizontal - .00485*vy) - 9.81
        if y + dt*vy < 0:
            x -= horizontal*y/vy
            return dict(speed=speed, angle=math.degrees(math.asin(fit.x[1]/speed)), carry=x/.9144)
        x += dt*horizontal
        y += dt*vy
        horizontal += dt*ax
        vy += dt*ay
    return None
