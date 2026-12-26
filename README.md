# Voidwright 16.28 for Windows

1. [Download the game](https://github.com/ivu04/voidwright/archive/refs/heads/windows.zip) (about 240 MB) and unpack the whole zip into a folder.
2. Start **Play Voidwright.bat**. The first time it puts the game together, which takes a few seconds. After that you can also start `Voidwright.exe` itself.

Windows may warn about an unknown publisher, because the game is not signed.

## "Unable to initialize video driver"

The game needs nothing else installed, but it does need a working graphics driver. It already tries Vulkan, Direct3D 12, OpenGL and Direct3D 11 by itself, so this message means that none of them works on the PC. That is usual on a freshly installed Windows.

1. Open Settings > Windows Update, install everything, also the drivers under Advanced options > Optional updates, and restart.
2. If it still doesn't start, install the driver of the graphics card from NVIDIA, AMD or Intel, and restart.

Virtual machines usually have no graphics driver that is good enough.
