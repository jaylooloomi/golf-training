from pathlib import Path
import time,subprocess
out=Path("evidence")
pkg="com.jaylooloomi.fairway"
def adb(*args):
 return subprocess.check_output(["adb",*args],timeout=60)
def sh(s):
 return adb("shell",s).decode(errors="replace")
def tap(x,y,sec=.65):
 sh(f"input tap {x} {y}")
 time.sleep(sec)
def shot(name):
 print(name,flush=True)
 (out/(name+".png")).write_bytes(adb("exec-out","screencap","-p"))
def start():
 sh("am force-stop "+pkg)
 print(sh("am start -W -n "+pkg+"/.MainActivity"))
 time.sleep(3)
def back():
 sh("input keyevent 4")
 time.sleep(.6)
sh("wm density 160; wm size 360x800")
time.sleep(2)
(out/"install.txt").write_bytes(adb("install","-r","app-release.apk"))
sh("logcat -c")
start()
shot("home")
tap(304,700);shot("emptyhistory");back()
for i in [1,2,3,0]:
 tap(320,60);shot("menu"+str(i));tap(280,45+i*48);shot("lang"+str(i))
start()
for i in [1,2,3,4,5,6,0]:
 tap(274,60);shot("audioMenu"+str(i));tap(250,48+48*i,1.5);shot("audio"+str(i))
 (out/f"sound{i}.txt").write_text(sh("dumpsys audio | grep -E 'player|piid|state:started|state:paused'"))
start()
tap(180,639,5);shot("straight")
tap(312,639);shot("speed")
tap(144,639);shot("seek")
tap(37,639);shot("play")
tap(37,639);shot("pause")
for i in range(6):
 tap(220,700);shot("labMenu"+str(i));tap(100,444+i*56,5);shot("demo"+str(i))
start()
tap(55,700,3);shot("camera");back();shot("cancel")
start()
adb("push","viewer/straight.mp4","/sdcard/Download/golf.mp4")
sh("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/golf.mp4")
time.sleep(2)
tap(137,700,3);shot("picker")
tap(80,185,6);shot("import")
tap(305,700);shot("history")
tap(100,720,5);shot("review")
start()
tap(305,700);shot("persist")
tap(320,722);shot("confirm")
tap(260,440);shot("deleted")
(out/"runtime.log").write_text(sh("logcat -d -v brief | grep -Ei 'flutter|fairway|AndroidRuntime|MediaCodec|ExoPlayer|FATAL EXCEPTION'"))
