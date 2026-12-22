#!/bin/sh
# Build VBXE Sheet with MADS (https://github.com/tebe6502/Mad-Assembler)
# The program is VBS.XEX (an 8.3 name for DOS); vbs.lst / vbs.lab for testing.
mkdir -p build
mads vbxesheet.asm -o:build/vbs.xex -l:build/vbs.lst -t:build/vbs.lab
