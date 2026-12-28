"""Footsteps: turns Kenney's "Impact Sounds" (kenney.nl, CC0) into the quiet WAVs the game plays.
usage: python3 steps.py <folder with footstep_*.mp3|ogg> <assets/audio>"""
import sys, glob, wave, subprocess
import numpy as np
from scipy.signal import butter, sosfilt
R = 22050
src, out = sys.argv[1:3]
for name, kind, top, length in (('snow', 'snow', 3800, .30), ('floor', 'carpet', 2400, .16), ('metal', 'wood', 1500, .20)):
    for i in range(5):
        f = glob.glob('%s/footstep_%s_%03d.*' % (src, kind, i))[0]
        x = np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', f, '-ac', '1', '-ar', str(R), '-f', 's16le', '-'], capture_output=True).stdout, '<i2') / 32768
        x = sosfilt(butter(2, [55, top], 'bandpass', fs=R, output='sos'), np.r_[np.zeros(40), x])[:int(length * R)]
        t = np.arange(len(x)) / R
        x = np.tanh(x * 1.6 / abs(x).max())                            # rounds off the click at the front
        x *= np.minimum(1, t / .004) * np.minimum(1, (t[-1] - t) / .06)
        x *= .16 / np.sqrt((x[:int(.12 * R)] ** 2).mean())             # equally loud, whatever the ground
        x = np.clip(x, -.95, .95)
        w = wave.open('%s/step_%s%d.wav' % (out, name, i), 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R)
        w.writeframes((x * 32767).astype('<i2').tobytes()); w.close()
