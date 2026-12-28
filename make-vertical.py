# Makes 1080x1920 versions of wallpapers whose subject is off-center.
# Number = where the subject sits, left to right (0-100). Delete a file in "vertical" and rerun to redo it.
# Uses the ffmpeg that comes with Wallpaper Alive. Without an NVIDIA card, run it with --cpu.
import os, json, re, subprocess, sys, winreg
from concurrent.futures import ThreadPoolExecutor
def library():
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r'Software\Valve\Steam') as k: steam = winreg.QueryValueEx(k, 'SteamPath')[0]
    with open(os.path.join(steam, 'steamapps', 'libraryfolders.vdf'), encoding='utf-8') as f:
        libs = [steam] + [p.replace('\\\\', '\\') for p in re.findall(r'"path"\s*"([^"]+)"', f.read())]
    for p in libs:
        if os.path.isdir(os.path.join(p, 'steamapps', 'common', 'Wallpaper Alive')): return os.path.join(p, 'steamapps')
    sys.exit('Could not find Wallpaper Alive in any Steam library.')
L = library()
B = os.path.join(L, 'common', 'Wallpaper Alive', 'config_service', 'resources', 'app', 'ffmpeg')
W = os.path.join(L, 'workshop', 'content', '2003310')
O = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'vertical')
C = json.load(open(os.path.join(os.path.dirname(O), 'centers.json')))
ENC = ['-c:v', 'h264_nvenc', '-preset', 'p5', '-rc', 'vbr', '-cq', '22', '-b:v', '0', '-maxrate', '20M', '-bufsize', '30M'] if '--cpu' not in sys.argv else ['-c:v', 'libx264', '-preset', 'fast', '-crf', '20']
def one(kv):
    i, c = kv; d = os.path.join(W, i); out = os.path.join(O, i + '.mp4')
    if os.path.exists(out): return i, 'already done'
    if not os.path.isdir(d): return i, 'not subscribed'
    f = [x for x in os.listdir(d) if not x.startswith('preview.') and x != 'info.json'][0]
    vf = f"crop='trunc(min(iw,ih*9/16)/2)*2':ih:'max(0,min(iw-ow,iw*{c/100}-ow/2))':0,scale=1080:1920:flags=lanczos,setsar=1,format=yuv420p"
    r = subprocess.run([B + r'\ffmpeg.exe', '-v', 'error', '-y', '-threads', '3', '-i', os.path.join(d, f), '-an', '-vf', vf, *ENC, '-movflags', '+faststart', '-f', 'mp4', out + '.part'],
                       capture_output=True, text=True, creationflags=0x4000)  # below-normal priority
    if r.returncode: return i, 'FAILED ' + r.stderr[-200:]
    os.replace(out + '.part', out); return i, f'{os.path.getsize(out)/1e6:.0f} MB'
os.makedirs(O, exist_ok=True)
with ThreadPoolExecutor(2) as e:
    for n, r in enumerate(e.map(one, C.items()), 1): print(n, *r, flush=True)
