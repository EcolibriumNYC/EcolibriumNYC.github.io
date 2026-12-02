#!/bin/sh
# Runs inside the container: a virtual screen, a window manager, the app on
# that screen, and noVNC serving the screen as a web page on port 6080.
Xvfb :1 -screen 0 1600x1000x24 &
export DISPLAY=:1
sleep 1
openbox &
x11vnc -display :1 -forever -shared -nopw -quiet -localhost &
"$@" &
exec websockify --web /usr/share/novnc 6080 localhost:5900
