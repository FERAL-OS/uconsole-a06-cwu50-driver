#!/usr/bin/env python3
# Fill the screen with one colour for a while, for checking banding.
# usage: DISPLAY=:0 python3 color.py '#404040' 5
# needs: sudo apt install python3-tk
import sys, tkinter as tk
colour = sys.argv[1] if len(sys.argv) > 1 else '#404040'
seconds = float(sys.argv[2]) if len(sys.argv) > 2 else 5
root = tk.Tk()
root.configure(bg=colour, cursor='none')
root.attributes('-fullscreen', True)
root.after(int(seconds * 1000), root.destroy)
root.mainloop()
