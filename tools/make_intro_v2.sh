set -e
cd /tmp/intro
F=/home/user/sunrunner/godot/fonts
O=$F/Audiowide-Regular.ttf; R=$F/Audiowide-Regular.ttf
V=/tmp/vo
seg() { # name in start count
  ffmpeg -v error -y -i $2 -vf "select='between(n\,$3\,$(( $3 + $4 - 1 )))',setpts=N/30/TB,fps=30,scale=540:960,format=yuv420p" -an -c:v libx264 -crf 14 -preset fast out/$1.mp4; }
ffmpeg -v error -y -framerate 30 -i sh_haven/f%04d.jpg -frames:v 321 -vf "format=yuv420p" -c:v libx264 -crf 14 out/s0.mp4
seg s1 dunes.avi 20 145
seg s2 action.avi 40 177
seg s3 gate.avi 85 141
seg s4 dunes.avi 170 72
seg s5 crystal.avi 30 81
seg s6 finale.avi 6 198
printf "file '%s'\n" s0.mp4 s1.mp4 s2.mp4 s3.mp4 s4.mp4 s5.mp4 s6.mp4 > out/list.txt
ffmpeg -v error -y -f concat -safe 0 -i out/list.txt -c copy out/cut.mp4
# text overlays
T="drawtext=fontfile=$O:text='CHAPTER COMPLETE':fontsize=34:fontcolor=0xffd27a:borderw=3:bordercolor=0x2a1030:x=(w-tw)/2:y=250:enable='between(t,23.9,26.0)':alpha='min(1,(t-23.9)*4)',\
drawtext=fontfile=$R:text='HARBOUR DISTRICT RELIT':fontsize=26:fontcolor=white:borderw=3:bordercolor=0x2a1030:x=(w-tw)/2:y=305:enable='between(t,24.2,26.0)':alpha='min(1,(t-24.2)*4)',\
drawtext=fontfile=$R:text='HAVEN  20%':expansion=none:fontsize=30:fontcolor=0xffd27a:borderw=3:bordercolor=0x2a1030:x=(w-tw)/2:y=350:enable='between(t,24.5,26.0)':alpha='min(1,(t-24.5)*4)',\
drawtext=fontfile=$R:text='CORAL DUNES':fontsize=34:fontcolor=white:borderw=3:bordercolor=0x2a1030:x=(w-tw)/2:y=740:enable='between(t,26.3,28.4)',\
drawtext=fontfile=$R:text='CRYSTAL SEA':fontsize=34:fontcolor=white:borderw=3:bordercolor=0x10204a:x=(w-tw)/2:y=740:enable='between(t,28.5,31.1)',\
drawtext=fontfile=$O:text='SUNRUNNER':fontsize=54:fontcolor=0xffd27a:borderw=4:bordercolor=0x2a1030:x=(w-tw)/2:y=520:enable='gte(t,33.6)':alpha='min(1,(t-33.6)*2)',\
drawtext=fontfile=$R:text='CHASE THE DUSK':fontsize=30:fontcolor=white:borderw=3:bordercolor=0x2a1030:x=(w-tw)/2:y=610:enable='gte(t,34.4)':alpha='min(1,(t-34.4)*2)',\
fade=t=in:st=0:d=0.8,fade=t=out:st=37.0:d=0.8"
# audio: voice lines at their starts, music under
ffmpeg -v error -y -i out/cut.mp4 -i $V/p1.wav -i $V/p2.wav -i $V/p3.wav -i $V/p4.wav -i $V/p5.wav -i $V/p6.wav -i $V/p7.wav \
 -i /home/user/sunrunner/godot/audio/music_run.ogg -filter_complex "\
[1]adelay=400:all=1[a1];[2]adelay=5200:all=1[a2];[3]adelay=10710:all=1[a3];[4]adelay=15540:all=1[a4];[5]adelay=21410:all=1[a5];[6]adelay=26100:all=1[a6];[7]adelay=31240:all=1[a7];\
[a1][a2][a3][a4][a5][a6][a7]amix=inputs=7:normalize=0,volume=1.6[vo];\
[8]atrim=0:38,volume=0.22,afade=t=in:d=2,afade=t=out:st=36.3:d=1.5[mu];\
[vo][mu]amix=inputs=2:normalize=0,alimiter=limit=0.95,aresample=44100[a];[0:v]$T[v]" \
 -map "[v]" -map "[a]" -t 37.8 -c:v libx264 -crf 18 -preset medium -c:a aac -b:a 160k -movflags +faststart out/intro-v2.mp4
ffprobe -v error -show_entries format=duration -of csv=p=0 out/intro-v2.mp4
