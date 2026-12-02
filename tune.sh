#!/bin/bash
# Change a live tuning value and re-run the panel init.
# usage: ./tune.sh jdt 0 | ./tune.sh vcom_delta 5 | ./tune.sh test_pattern 3 | ./tune.sh test_pattern -1
P=/sys/module/panel_cwu50/parameters
if [ ! -e "$P/$1" ]; then echo "no such parameter: $1"; exit 1; fi
echo "$2" | sudo tee "$P/$1" > /dev/null
export DISPLAY=:0
xrandr --output DSI-1 --off
sleep 1
xrandr --output DSI-1 --auto --rotate right --primary --pos 0x0 --output HDMI-1 --off
sleep 2
dmesg | grep tuning | tail -1
