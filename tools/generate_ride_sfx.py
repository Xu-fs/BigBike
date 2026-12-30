"""Original, deterministic mechanical/weather Foley for BigBike. NumPy is only needed to regenerate."""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[1] / "native" / "presentation" / "sounds"
OUT.mkdir(parents=True, exist_ok=True)
SR = 24000
rng = np.random.default_rng(5703)

def noise(n, low, high):
    # Periodic band-limited noise: no discontinuous random sample at the loop joint.
    f = np.fft.rfftfreq(n, 1/SR)
    spec = np.fft.rfft(rng.standard_normal(n))
    spec *= (1-np.exp(-(f/max(low, 1))**2))*np.exp(-(f/high)**2)
    x = np.fft.irfft(spec, n)
    return x / max(np.std(x), 1e-6)

def clock(seconds):
    n = round(seconds*SR)
    return n, np.arange(n)/SR

def transients(t, hz, decay, jitter=0):
    # Integer pulses across a loop; random accents with periodic wrapping.
    y = np.zeros_like(t)
    count = max(1, round(len(t)/SR*hz))
    for i in range(count):
        at = i*len(t)/count + rng.uniform(-jitter,jitter)*SR
        idx = (np.arange(round(decay*7*SR))+round(at))%len(t)
        env = np.exp(-np.arange(len(idx))/(decay*SR))
        np.add.at(y,idx,env*rng.uniform(.4,1))
    return y

def save(name, x, peak=.72, oneshot=False):
    x = x - np.mean(x)
    if oneshot:
        r = min(round(.025*SR),len(x)//2)
        x[:r] *= np.linspace(0,1,r)
        x[-r:] *= np.linspace(1,0,r)
    x = np.tanh(x*.6)
    x *= peak/max(np.max(np.abs(x)),1e-6)
    with wave.open(str(OUT/(name+".wav")),"wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x*32767).astype("<i2").tobytes())

n,t=clock(4)
save("dirt", .54*noise(n,80,650)+.16*noise(n,600,3700)+.25*transients(t,36,.009,.011)*noise(n,500,2800))
save("gravel", .3*noise(n,70,650)+.65*noise(n,500,5100)*transients(t,48,.009,.009)+.23*noise(n,700,5200))
p=transients(t,10,.032,.003)
save("wood", .30*noise(n,50,500)+p*(.38*noise(n,110,1800)+.25*np.sin(2*np.pi*152*t)))
save("chain", .18*noise(n,200,1200)+transients(t,22,.006,.008)*(.30*noise(n,1600,6200)+.1*np.sin(2*np.pi*2200*t)))
save("ratchet", transients(t,32,.003,.0006)*(.5*noise(n,1800,8000)+.3*np.sin(2*np.pi*2750*t)))
save("brake", .40*noise(n,400,4500)+.14*np.sin(2*np.pi*860*t)*(0.6+0.4*np.sin(2*np.pi*2*t)))
save("wind", (.46*noise(n,42,550)+.23*noise(n,250,2800))*(.78+.16*np.sin(2*np.pi*.5*t)+.06*np.sin(2*np.pi*1.25*t)))
n,t=clock(8)
save("river", (.45*noise(n,180,1450)+.32*noise(n,750,6800))*(.88+.12*np.sin(2*np.pi*.625*t)))
save("waterfall", .50*noise(n,70,650)+.38*noise(n,350,5000))
save("rain", .34*noise(n,500,6500)+.55*transients(t,90,.004,.014)*noise(n,600,8000))
n,t=clock(.68)
save("landing", (.65*np.sin(2*np.pi*(75*t-19*t*t))*np.exp(-t*15)+.8*noise(n,65,1600)*np.exp(-t*19)+.19*noise(n,700,5000)*np.exp(-t*11)),oneshot=True)
n,t=clock(.95)
save("crash", .6*noise(n,50,1000)*np.exp(-t*8)+.42*noise(n,700,4800)*np.exp(-((t-.15)/.16)**2)+.3*noise(n,250,1800)*np.exp(-((t-.33)/.12)**2),oneshot=True)
n,t=clock(.38)
save("checkpoint", .5*np.sin(2*np.pi*740*t)*np.exp(-t*15)+.45*np.sin(2*np.pi*1120*t)*np.exp(-np.maximum(t-.075,0)*12)*(t>.075),oneshot=True)
n,t=clock(.9)
save("splash", (.42*noise(n,180,2100)+.3*noise(n,900,6500))*np.exp(-t*7),oneshot=True)
n,t=clock(.8)
save("finish", .28*noise(n,700,4900)*np.exp(-t*25)+.45*np.sin(2*np.pi*938*t)*np.exp(-t*8)+.24*np.sin(2*np.pi*1547*t)*np.exp(-t*10),oneshot=True)
print("Wrote",len(list(OUT.glob("*.wav"))),"original Foley assets.")
