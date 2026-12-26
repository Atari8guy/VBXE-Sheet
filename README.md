# VBXE Sheet

An 80-column spreadsheet for the Atari 8-bit with the VBXE video upgrade.

**Version 1.0.1** · AI-coded (Claude Opus 5.5)

## Features

- **SynCalc compatible**: uses SynCalc's file format, so old sheets load straight in and sheets you save still open in SynCalc
- **80 columns**: far more of your sheet on screen at once
- **Optional Mouse-driven menus**: a menu bar with drop-down menus, when paired with an Atari ST mouse
- **Mouse in either port**: joystick port 2 by default, or port 1 from the Options menu, remembered in the settings file
- **Smarter formulas**: supports NOT inside @IF and calculates nested @IF statements properly
- **CSV export**: Data > Save CSV writes any range for Excel, LibreOffice or Google Sheets, alongside SynCalc's DIF and text files
- **Folders in the file box**: browse folders, make new ones (Ctrl+N), delete empty ones, and delete or rename files without leaving the program
- **Your choice of DOS**: runs under MyDOS or SpartaDOS X

## Changes

- **1.0.1** (26 Dec 2026): fixes stripes of garbage above the menu bar and below the status line while a file loads or saves (seen with banked memory in use).
- **1.0**: first release.

## Requirements

- 64K Atari 8-bit with VBXE (NTSC or PAL)
- Atari ST mouse (optional)
- MyDOS or SpartaDOS X

## Files

| File | What it is |
| --- | --- |
| `VBS.XEX` | The program |
| `VBXE Sheet User Manual.pdf` | Full user manual |
| `VBXE Sheet Quick Reference.pdf` | Quick reference card |
| `source/` | The full 6502 source, test tools and manual source |

## Building from source

VBXE Sheet is written in 6502 assembly for [MADS](https://github.com/tebe6502/Mad-Assembler). With `mads` on your path, run `build.sh` (or `build.bat` on Windows) in the `source` folder; it writes `build/vbs.xex`, byte for byte the same as the `VBS.XEX` here. `source/README.md` has the development notes, milestone by milestone, and `source/tools` the Python simulator and tests used to check each build.

## How it was made

I designed VBXE Sheet, wrote the requirements and tested every build on my own NTSC VBXE Atari (PAL in the Altirra emulator). The code was written by Claude Opus 5.5, an AI model from Anthropic.

## Feedback

Feature requests are welcome in the AtariAge thread or as an issue here.

More of my Atari projects: https://atari8guy.wordpress.com
