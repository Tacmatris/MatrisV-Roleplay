"""Prueffigur in Sitzhaltung (GTA-Freemode-Proportionen), nur fuer Vorschau und Sitzpruefung."""
import math
import numpy as np
from bike import Part, SEAT_F, W, GRIP
from geom import Kit

THIGH, CALF, UARM, FARM = .425, .425, .275, .255


def ik(a, b, l1, l2, hint):
    d = b - a
    D = np.linalg.norm(d)
    ok = D <= l1 + l2
    q = min(D, (l1+l2)*.9999)
    x = (q*q + l1*l1 - l2*l2)/(2*q)
    h = math.sqrt(max(0, l1*l1 - x*x))
    u = d/D
    p = hint - u*(hint @ u)
    return a + u*x + p/np.linalg.norm(p)*h, ok, D


def pose():
    pelvis = SEAT_F + np.array([0, -.03, .075])
    chest = pelvis + np.array([0, .165, .47])
    head = chest + np.array([0, .07, .24])
    j, rep = {"spine": (pelvis, chest)}, []
    j["neck"] = (chest, head)
    for s in (-1, 1):
        hip = pelvis + [.095*s, .02, -.01]
        ankle = W(.215*s, 500, .357)
        knee, ok, D = ik(hip, ankle, THIGH, CALF, np.array([.20*s, 1, .6]))
        a = math.degrees(math.acos(np.clip(((hip-knee) @ (ankle-knee))/(np.linalg.norm(hip-knee)*np.linalg.norm(ankle-knee)), -1, 1)))
        rep.append(("Bein", s, ok, round(D, 3), "Kniewinkel", round(a), "Knie", knee.round(3)))
        sh = chest + [.185*s, 0, -.02]
        hand = W(GRIP[0]*s, GRIP[1]-10, GRIP[2]+.03)
        el, ok, D = ik(sh, hand, UARM, FARM + .06, np.array([.7*s, -.2, -.6]))
        a = math.degrees(math.acos(np.clip(((sh-el) @ (hand-el))/(np.linalg.norm(sh-el)*np.linalg.norm(hand-el)), -1, 1)))
        rep.append(("Arm", s, ok, round(D, 3), "Ellbogenwinkel", round(a)))
        for n, p, q in (("thigh", hip, knee), ("calf", knee, ankle), ("uarm", sh, el), ("farm", el, hand)):
            j[n + str(s)] = (p, q)
        j["foot" + str(s)] = (ankle + [0, -.06, -.055], ankle + [0, .17, -.060])
    return j, head, rep


def parts():
    K = Kit(0)
    j, head, _ = pose()
    R = {"spine": .125, "neck": .055, "thigh": .072, "calf": .052, "uarm": .045, "farm": .038, "foot": .038}
    out = []
    for n, (a, b) in j.items():
        r = R[n.rstrip("-1")]
        l = np.linalg.norm(b-a)
        pr = [(-r + r*(1-math.cos(t)), r*math.sin(t)) for t in np.linspace(0, math.pi/2, 6)] + [(l + r*math.sin(t), r*math.cos(t)) for t in np.linspace(0, math.pi/2, 6)]
        out.append(Part("m", "skin", K.lathe(pr, a, b-a, 18)))
    out.append(Part("m", "skin", K.lathe([(-.12*math.cos(t), .095*math.sin(t)) for t in np.linspace(0, math.pi, 12)], head, (0, 0, 1), 20)))
    return out


if __name__ == "__main__":
    for r in pose()[2]:
        print(*r)
