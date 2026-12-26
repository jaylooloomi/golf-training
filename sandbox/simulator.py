"""Deterministic driving-range simulator, independent of the tracker.

World axes (m): X right, Y up, Z downrange. The tee sits at X=Z=0.
Pixels are measured from the top left. Times are exposure centres in seconds.
The physics are synthetic test inputs, not validated predictions of real carry.
"""
from bisect import bisect_right
from dataclasses import dataclass
from math import cos, exp, hypot, pi, radians, sin, sqrt, tan
from random import Random

import cv2
import numpy as np

SCENES = ("straight", "left", "right", "occlusion", "clutter", "empty")
RADIUS = 0.04267 / 2
GRAVITY = 9.80665
DT = 1 / 240
AIR = 0.5 * 1.204 * pi * RADIUS ** 2 / 0.04593


@dataclass(frozen=True)
class Flight:
    speed: float
    angle: float
    heading: float
    rpm: int
    spin_axis: float
    crosswind: float
    headwind: float
    variant: bool = False


def trajectory(shot, air=AIR):
    """Midpoint integration. Stop when the ball *surface* reaches the turf.

    The baseline uses constant lift/drag coefficients and steady spin. Alternate
    dynamics vary drag with airspeed and let spin decay. At zero air density the
    solution can be checked against the analytic ballistic range.
    """
    elev, az, axis = map(radians, (shot.angle, shot.heading, shot.spin_axis))
    vx = shot.speed * cos(elev) * sin(az)
    vy = shot.speed * sin(elev)
    vz = shot.speed * cos(elev) * cos(az)
    x, y, z = 0., RADIUS, 0.
    times = [0.]
    path = [(x, y, z)]
    # Horizontal spin component gives lift. Tilting the axis bends the shot.
    sx, sy = -cos(axis), sin(axis)

    def acceleration(t, u, v, w):
        u -= shot.crosswind
        w += shot.headwind
        s = sqrt(u*u + v*v + w*w)
        cd = 0.255
        cl = 0.105 + 0.000031 * shot.rpm
        if shot.variant:
            cd = 0.225 + 0.085 / (1 + exp((s - 35) / 6))
            cl *= exp(-t / 11)
        k = air * s
        return (k * (cl*sy*w - cd*u),
                k * (-cl*sx*w - cd*v) - GRAVITY,
                k * (cl*(sx*v - sy*u) - cd*w))

    for step in range(1, 2401):
        t = (step - 1) * DT
        ax, ay, az = acceleration(t, vx, vy, vz)
        mx, my, mz = vx + ax*DT/2, vy + ay*DT/2, vz + az*DT/2
        ax, ay, az = acceleration(t + DT/2, mx, my, mz)
        vx, vy, vz = vx + ax*DT, vy + ay*DT, vz + az*DT
        if y + my*DT <= RADIUS:
            dt = (RADIUS - y) / my
            times.append(t + dt)
            path.append((x + mx*dt, RADIUS, z + mz*dt))
            return times, path
        times.append(step * DT)
        x, y, z = x + mx*DT, y + my*DT, z + mz*DT
        path.append((x, y, z))
    raise ValueError("flight exceeded 10 seconds")


def position(flight, t):
    times, path = flight
    if t <= 0:
        return path[0]
    if t >= times[-1]:
        return path[-1]
    i = bisect_right(times, t)
    weight = (t - times[i-1]) / (times[i] - times[i-1])
    return tuple(a + (b-a)*weight for a, b in zip(path[i-1], path[i]))


def project(xyz, camera):
    """Project the ball centre, returning x, y and radius in pixels."""
    x, y, z = xyz
    pitch = radians(camera["pitch"])
    down, forward = camera["height"] - y, camera["distance"] + z
    depth = down * sin(pitch) + forward * cos(pitch)
    scale = camera["f"] / depth
    return (camera["cx"] + (x + camera["offset_x"]) * scale,
            camera["cy"] + (down*cos(pitch) - forward*sin(pitch)) * scale,
            RADIUS * scale)


def _range(w, h, cam, scene, night, rng, seed):
    """BGR background, generated once per clip. The range is deliberately
    textured and has static highlights, signs and vertical net supports."""
    image = np.empty((h, w, 3), np.uint8)
    horizon = round(cam["cy"] - cam["f"] * tan(radians(cam["pitch"])))
    u = w / 540
    def line(p, q, rgb, thickness=1):
        cv2.line(image, p, q, rgb, max(1, round(thickness*u)), cv2.LINE_AA)

    # Sky, tree line, poles and fine mesh.
    image[:horizon] = np.linspace((124, 74, 35), (198, 154, 114), horizon)[:, None, :]
    for x in range(-20, w+20, round(9*u)):
        r = round(rng.uniform(9, 36)*u)
        cv2.circle(image, (x, horizon), r,
                   (rng.randint(41, 70), rng.randint(75, 114), 30), -1)
    for x in range(0, w, round(19*u)):
        line((x, 0), (x, horizon), (142, 125, 85))
    for y in range(0, horizon, round(24*u)):
        line((0, y), (w, y), (141, 116, 71))
    for fraction in (.06, .31, .72, .95):
        x = round(fraction*w)
        line((x, 0), (x, horizon), (61, 65, 43), 3)
        line((x, 0), (x+round(.09*w), horizon), (80, 80, 55))
        for j in range(4):
            cv2.circle(image, (x+round((j-1.5)*10*u), int(h*.14)),
                       round(4*u), (210, 243, 245), -1, cv2.LINE_AA)
    # Perspective mowing stripes, range targets and a rubber-edged hitting mat.
    turf = h - horizon
    image[horizon:] = np.linspace((61, 127, 79), (38, 89, 50), turf)[:, None, :]
    for i in range(-6, 6, 2):
        cv2.fillConvexPoly(image, np.array([
            (w//2, horizon), (w//2 + i*w//3, h), (w//2 + (i+1)*w//3, h)
        ], np.int32), (42, 108, 66))
    for fx, fy, label in ((.14, .08, "75"), (.76, .04, "125"), (.91, .18, "50")):
        x, y = round(w*fx), horizon+round(turf*fy)
        cv2.ellipse(image, (x, y), (int(w*fy*.9), round(4*u)), 0, 0, 360,
                    (97, 145, 108), -1, cv2.LINE_AA)
        line((x, y), (x, y-round(17*u)), (205, 205, 211))
        cv2.putText(image, label, (x-round(8*u), y-round(17*u)),
                    cv2.FONT_HERSHEY_SIMPLEX, .34*u, (214, 230, 232), 1, cv2.LINE_AA)
    mat_y = round(h*.60)
    mat = np.array([(int(.16*w), mat_y), (int(.82*w), mat_y),
                    (w+30, h), (-30, h)], np.int32)
    cv2.fillConvexPoly(image, mat, (46, 106, 40))
    cv2.polylines(image, [mat], True, (37, 59, 48), round(7*u), cv2.LINE_AA)
    line((int(.72*w), mat_y), (int(.86*w), h), (63, 131, 67), 2)
    if night:
        image = cv2.convertScaleAbs(image, alpha=.56, beta=5)
    noise = np.random.default_rng(seed).normal(0, 3, (h//2, w//2)).astype(np.float32)
    texture = cv2.resize(noise, (w, h))
    cv2.add(image, cv2.merge([texture]*3), image, dtype=cv2.CV_8U)
    if scene == "clutter":
        for _ in range(15):
            x = round(rng.choice([.12, .78]) * w + rng.uniform(-.08,.08)*w)
            y = round(rng.uniform(.68, .93)*h)
            cv2.circle(image, (x, y), round(5*u), (210, 230, 235), -1, cv2.LINE_AA)
    return image


def _ball(im, p, a, b, value):
    # Integrate exposure on a small supersampled tile. A subpixel ball gets
    # progressively dimmer as its projected area falls below one pixel.
    x, y, r = p
    x0 = max(0, int(min(a[0], x, b[0])-r-3))
    x1 = min(im.shape[1], int(max(a[0], x, b[0])+r+4))
    y0 = max(0, int(min(a[1], y, b[1])-r-3))
    y1 = min(im.shape[0], int(max(a[1], y, b[1])+r+4))
    if x1 <= x0 or y1 <= y0:
        return
    k = 8
    tile = np.zeros(((y1-y0)*k, (x1-x0)*k), np.uint8)
    length = hypot(a[0]-b[0], a[1]-b[1])
    samples = min(15, 1 + int(2*length))
    for i in range(samples):
        f = (i+.5)/samples
        cx = round((a[0] + f*(b[0]-a[0]) - x0 + .5)*k - .5)
        cy = round((a[1] + f*(b[1]-a[1]) - y0 + .5)*k - .5)
        # Sum each exposure sample with saturation-free integer accumulation.
        dot = np.zeros_like(tile)
        cv2.circle(dot, (cx, cy), max(1, round(k*r-.45)), 255//samples, -1)
        cv2.add(tile, dot, tile)
    alpha = cv2.resize(tile, (x1-x0, y1-y0), interpolation=cv2.INTER_AREA)
    alpha = alpha.astype(np.float32) / 255
    if im.ndim == 3:
        alpha = alpha[..., None]
    patch = im[y0:y1, x0:x1]
    patch[:] = patch*(1-alpha) + value*alpha


def _club(im, dt, origin, miss):
    """Dark head and shaft sweeping over the mat, including on a miss."""
    if abs(dt) > .19:
        return
    w = im.shape[1]
    u = w/540
    theta = dt*11
    x = round(origin[0] - w*.46*sin(theta) + (.11*w if miss else 0))
    y = round(origin[1] - w*.72*(1-cos(theta)))
    cv2.line(im, (x, y), (round(-.11*w), round(origin[1]-.40*w)),
             (38, 38, 38), max(1, round(2*u)), cv2.LINE_AA)
    cv2.ellipse(im, (x, y), (round(11*u), round(6*u)), -theta*40, 0, 360,
                (28, 28, 28), -1, cv2.LINE_AA)


def generate(seed: int, scene: str, width: int = 540, fps: int = 60,
             variant: bool = False, color: bool = False):
    """Return a lazy frame iterator and separate JSON-compatible truth.

    Frames are full range uint8 luma, or BGR when color=True. Pass only the
    frames and their timestamps to a tracker. All random choices use local RNGs.
    """
    if scene not in SCENES or width < 180 or fps < 24 or seed < 0:
        raise ValueError("invalid scene, width, fps or seed")
    rng = Random(seed)
    w, h = width, width * 16 // 9
    cam = dict(f=w*rng.uniform(1.28, 1.46), cx=w/2, cy=h/2,
               height=rng.uniform(1.02, 1.25), distance=rng.uniform(2.65, 3.35),
               pitch=rng.uniform(2, 6), offset_x=rng.uniform(-.09, .09))
    night = rng.random() < .33
    duration = rng.uniform(.22, .35)
    shutter = rng.uniform(.0007, .0019) if night else rng.uniform(.00035, .0011)
    sign = {"left": -1, "right": 1}.get(scene, 0)
    heading = sign*rng.uniform(4, 10) if sign else rng.uniform(-1.4, 1.4)
    shot = Flight(rng.uniform(36, 67), rng.uniform(9, 22), heading,
                  rng.randint(2100, 3900), sign*rng.uniform(5, 17),
                  rng.uniform(-3, 3), rng.uniform(-3, 3), variant)
    miss = scene == "empty"
    flight = trajectory(shot)
    landing = flight[1][-1]
    origin = project((0, RADIUS, 0), cam)
    beam = round(h*.49)
    half = round(h*.018)
    if scene == "occlusion":
        # Arrange a real interruption even when a fast ball would cross the
        # whole beam *between* two exposures. The beam never moves in the clip.
        nearest_y = min((project(position(flight, i/fps-duration), cam)[1]
                         for i in range(round(fps*.9))),
                        key=lambda y: abs(y-beam))
        if abs(nearest_y - beam) > half - 5*w/540:
            beam = round(nearest_y)
    truth = dict(impact=None if miss else duration,
                 speed=None if miss else shot.speed,
                 angle=None if miss else shot.angle,
                 carry=None if miss else hypot(landing[0], landing[2])/.9144,
                 landing=None if miss else landing,
                 flight_time=None if miss else flight[0][-1],
                 shot=None if miss else vars(shot), camera=cam, frames=[],
                 exposure=shutter, night=night)
    samples = []
    for idx in range(round(fps*.9)):
        t = idx / fps
        dt = t-duration
        xyz = position(flight, 0 if miss else dt)
        p = project(xyz, cam)
        x, y, r = p
        a = project(position(flight, dt-shutter/2), cam) if not miss else p
        b = project(position(flight, dt+shutter/2), cam) if not miss else p
        blocked = scene == "occlusion" and abs(y-beam) <= half+r+abs(a[1]-b[1])/2
        visible = (not miss and dt >= 0 and r >= .68 and not blocked
                   and r <= x < w-r and r <= y < h-r)
        truth["frames"].append(dict(t=t, x=x, y=y, visible=visible, xyz=xyz))
        samples.append((dt, p, a, b))

    def frames():
        background = _range(w, h, cam, scene, night, rng, seed)
        if not color:
            background = cv2.cvtColor(background, cv2.COLOR_BGR2GRAY)
        brightness = rng.randint(238, 255)
        for dt, p, a, b in samples:
            frame = background.copy()
            _club(frame, dt, origin, miss)
            if scene == "clutter" and -.05 < dt < .50:
                # A moving ball from the neighbouring lane, outside the tee box.
                other = (w*(.90-.40*dt), h*(.62-.75*dt), 2.2*w/540)
                _ball(frame, other, other, other, 237)
            _ball(frame, p, a, b, brightness)
            if scene == "occlusion":
                frame[beam-half:beam+half+1] = 43
                frame[beam-half:beam-half+2] = 85
            yield frame

    return frames(), truth
