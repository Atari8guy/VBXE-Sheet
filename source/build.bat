@echo off
rem Build VBXE Sheet with MADS (mads.exe on the PATH)
if not exist build mkdir build
mads vbxesheet.asm -o:build\vbs.xex -l:build\vbs.lst -t:build\vbs.lab
