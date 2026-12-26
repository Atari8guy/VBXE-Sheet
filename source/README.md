# VBXE Sheet - Version 1.0

An 80-column, SynCalc-compatible spreadsheet for Atari 8-bit computers with a
VBXE, under MyDOS or SpartaDOS X, with an ST mouse and dropdown menus.

Build with MADS 2.1.7: `build.sh` (or `build.bat`). Output: `build/vbs.xex`
(VBS.XEX, an 8.3 name for DOS), plus `vbs.lst` and `vbs.lab`. The tests in
tools/ take the .xex and .lab as arguments.

Status: every feature has been checked on real hardware (NTSC VBXE, MyDOS
and SpartaDOS X); PAL in Altirra. The sections below are the development
history, milestone by milestone; the newest are at the end.

# Milestone 4

Milestone 4 adds the Atari ST mouse (joystick port 2, leaving port 1 free), the menu bar with
dropdown menus, click to move the cursor and drag to select a range.

## Mouse

- Move the mouse: the pointer is an arrow, drawn into the character cell under
  the mouse (so it moves a character at a time). It appears once the mouse is
  first used. Font slot $FF holds the arrow glyph: the cell's own character
  with the arrow and a one-pixel gap drawn over it, in yellow on dark
  backgrounds and black on light ones.
- Click a cell to move the cursor there. Press and drag to select a range (green);
  Shift + Delete erases every cell in it. Moving with the keyboard ends the selection.
- Click a menu title to open it, then click an item; or press on the title, drag
  to the item and release. Click anywhere else to close.

Settings at the top of src/mouse.asm: MOUSE_PORT (2, or 1), MOUSE_INVX /
MOUSE_INVY (1 = reverse an axis; both are 1, which is right for an ST mouse as
tested on Brett's machine) and MOUSE_XDIV / MOUSE_YDIV (mouse counts per
character; higher = slower).

## Menus from the keyboard

OPTION opens the menus (the last one used). Left / right move between menus,
up / down between items (with or without Ctrl), Return or the highlighted letter
chooses, Esc or OPTION closes. (At milestone 4, items for later milestones were
dimmed and said "Not available yet"; every item works in Version 1.0.)

Quitting (Esc on the sheet, or File > Quit) asks "Quit to DOS?" first; No is the
default, so Return after an accidental Esc is safe. Y / N, Return, Esc, the
arrows or a click answer it.

Working now: File > Quit, Edit > Edit cell, Edit > Erase, Options > Key click
(also Ctrl + K), Help > About.

## How the mouse is read

POKEY timer 2 interrupts about 980 times a second (15 kHz clock / 16). The handler
decodes the quadrature lines of the ST mouse (port 2: X on PORTA bits 4-5, Y on
bits 6-7) into counts; the main loop turns counts into pointer moves. Left button
= TRIG1. On exit the timer interrupt is switched off and its vector restored.
The dropdowns save the screen under them in normal RAM (CPU copy, up to 1K)
rather than with the blitter: simpler, and fast enough for a menu.

# Milestone 3


Milestone 3 adds the cell store in VBXE RAM and entering, editing and erasing
labels and numbers. Numbers show with SynCalc's default format (2 decimals,
right-justified); labels are right-justified and long labels run on into empty
cells to the right. Formulas come in milestone 5.

## Keys

On the sheet:

| Key | Action |
| --- | --- |
| Ctrl + arrows | Move one cell |
| Shift + Ctrl + arrows | Move a screen at a time |
| Tab / Shift + Tab | Right / left one cell |
| Shift + Clear | Home (A1) |
| Ctrl + , / Ctrl + . | Narrow / widen the current column (until the Width command, milestone 7) |
| Any character | Start an entry |
| Return | Edit the current cell |
| Shift + Delete | Erase the current cell |
| Esc | Quit to DOS (asks first) |

While entering:

| Key | Action |
| --- | --- |
| Return | Store, then move one cell in the direction you last moved (like SynCalc) |
| Esc | Cancel |
| Ctrl + left / right | Move within the entry |
| Backspace / Ctrl + Delete | Delete left of / at the cursor |
| Shift + Clear | Clear the entry |

The first character of the entry decides what it is, and can be changed while
typing (the status line follows): a digit or . + - @ makes a value, " makes a label
(the quote is not stored), anything else makes a label. Editing a label that
starts like a value shows it with a leading " so it stays a label.

The status line shows Ready / Label / Value, and Free: the cell heap left, in K.
Error messages (such as "Not a number") show in white on red with a beep, until
the next key. Keys click like the Atari's own; an on/off option comes with the
menus in milestone 4.

## Cell store (src/store.asm)

- Index: 2 bytes per cell (128 x 255) at VRAM $10000-$1FEFF: the cell's record
  as a paragraph number, 0 = empty. Any cell is found with one lookup.
- Heap: VRAM $20000-$7FFFF in 16-byte paragraphs (383K free at start). A record
  is the SynCalc flag and format bytes, the length, a 6-byte value (for numbers
  and, later, formula results) and the label text or formula tokens: 1-9
  paragraphs. Records never cross a 4K bank, so one bank switch reads one.
- Freed records go on a free list for their size and are reused first; the few
  paragraphs left at the end of a bank go on the free lists too, so nothing is lost.
- Numbers are stored exactly as SynCalc stores them: 00 + BCD, or 19 00 + BCD for
  a negative number.

## Milestone 1

Detects VBXE, sets up an 80 x 24 text screen in VBXE VRAM and draws the static
layout: menu bar, entry line, column letters A-H, rows 1-20, status line, and the
cell cursor on A1. Esc switches VBXE off and returns to DOS with a clean screen.
On a machine without VBXE it prints a message, waits for a key and returns.

At milestone 1 the program was 8,901 bytes; Version 1.0 is 41,762.

## Files

The table lists the files from milestones 1-4; later sections name the files
they added (src/ also holds the formula, function, file, command, overlay and
help code, and tools/ a test script per step).

| File | Contents |
| --- | --- |
| vbxesheet.asm | Main program: start-up, key loop, exit, no-VBXE message |
| inc/hw.inc | Atari OS and hardware equates |
| inc/vbxe.inc | VBXE register offsets, XDL bits, text attribute notes |
| inc/memmap.inc | Memory map, zero page, screen geometry |
| src/vbxe.asm | Detection, MEMAC banking, font, XDL, palette, display on/off |
| src/screen.asm | Text output, number printing, menu bar and status line |
| src/view.asm | Sheet window: cursor, scrolling, column layout, key handling |
| src/store.asm | Cell store: index, heap, get / put / erase, free memory |
| src/render.asm | Number formatting and drawing cells |
| src/edit.asm | Entry editor, keyboard to ATASCII, number parsing |
| src/keytab.asm | Key code to ATASCII tables (generated) |
| src/sound.asm | Key click and error beep |
| src/mouse.asm | ST mouse interrupt, pointer, buttons |
| src/menu.asm | Menu bar, dropdowns, About box, actions |
| src/menudata.asm | Menu items (generated by tools/genmenus.py) |
| tools/vbxesim.py | Runs the .xex on a 6502 emulator with a simulated VBXE and renders VRAM to PNG |
| tools/m2test.py | Scripted key test for milestone 2 (uses vbxesim.py) |
| tools/m3test.py | Milestone 3 test: typing, editing, erasing, store stress test |
| tools/m4test.py | Milestone 4 test: mouse decoding, pointer, menus, click and drag selection |
| tools/genmenus.py | Generates src/menudata.asm from a list of menus and items |
| docs/expected-screen.png | Start-up screen as rendered by the simulator |
| docs/m2-scrolled-DX255.png | After scrolling to DX255 and widening DX to 36 |

## Memory map

CPU (64K XL/XE, BASIC off):

| Range | Use |
| --- | --- |
| $0080-$0095 | Zero page used by VBXE Sheet |
| $3000-$7FFF | Program code and data (above MEMLO under MyDOS and SDX) |
| $8000-$8FFF | MEMAC A window: 4K view of VBXE VRAM, bank switched per access |
| $9000-$9B8F | Overlay area: one overlay at a time, copied from VRAM (src/ovl.asm) |
| $9B90-$9C3F | Work areas for the fast multiply and divide (fpw_*) |
| $9C40-$9FFF | Fast multiply and divide (src/fp.asm), kept in VRAM, copied back at start |

VBXE VRAM (512K):

| Range | Use |
| --- | --- |
| $00000-$000FF | XDL |
| $00800-$00FFF | Font: OS font in chars 0-127, inverse copy in 128-255 |
| $01000-$01EFF | Text screen, 80 x 24 cells x 2 bytes |
| $02000-$0EFFF | Overlays, one 4K bank each (src/ovl.asm) |
| $0F000-$0FFFF | Sort keys (Command > Sort) |
| $10000-$1FEFF | Cell index (2 bytes per cell) |
| $20000-$7FFFF | Cell heap, 16-byte paragraphs |

## Fixes after the first run on real VBXE (coloured bars, no text)

- MEMAC_CONTROL: bit 3 is CPU enable (MCE) and bit 2 is ANTIC enable (MAE). The
  first build had them swapped ($84), so every write to the window went to normal
  RAM, VRAM stayed uninitialised, and VBXE ran a garbage XDL. Now $88.
- Text XDL entry no longer sets XDLC_HR: text mode is 80 columns on the hi-res
  grid at normal width by itself.

## Confirmed on real VBXE

- Attribute byte: bits 6-0 = foreground colour, bit 7 = opaque background in
  colour (attribute). Confirmed on Brett's machine; the palette and ATTR_*
  values are in src/init.asm and src/vbxe.asm.

The status line shows the detected core (e.g. "VBXE FX 1.26 at D640").

## How it was tested

- No-VBXE path: run in atari800 5.0 (no VBXE): message shown, waits for a key.
- VBXE path: run on py65 with a simulated FX 1.26 at $D640 (tools/vbxesim.py).
  The program reaches the key loop after 27,523 instructions with VBXE display on,
  MEMAC at $88, and the XDL, font, palette and screen as rendered in
  docs/expected-screen.png.
- Esc: VBXE display and MEMAC off, DOS display list restored, E: closed and reopened.
- Later tested on real VBXE under MyDOS and SpartaDOS X (NTSC), and PAL in Altirra.

## Milestone 2 testing

tools/m2test.py presses keys on the simulated machine and checks the cursor and
window after each step: moving and scrolling, page down to row 255, right to DX,
widening DX to 36 (5 columns fit), narrowing A to 1 (9 fit), and stopping at every
edge. It found one bug, now fixed: page down near the bottom wrapped past row 255.

## Milestone 3 testing

tools/m3test.py types entries on the simulated machine (the OS number routines
AFP and FASC are stood in for by Python; the real OS does this on hardware):
labels, numbers with rounding (123.456 -> 123.46, 99.995 -> 100.00, -0.001 ->
0.00), a number too big for the column (>>>>), a long label overflowing, a quoted
label, the formula message, editing a cell and erasing one. It then fills the
store with 2,685 maximum-size cells until it is full, reads a sample back, erases
everything (all 24,575 paragraphs free again) and refills it from the free lists.

## Milestone 4 testing

tools/m4test.py: the interrupt handler decodes simulated quadrature sequences (12
steps one way, 8 back, 4 on Y); the pointer appears and follows the mouse and
restores the cells it leaves; OPTION, arrows, Return and Esc drive the menus; key
click toggles from its menu and with Ctrl + K; clicking titles opens menus,
dimmed items report "Not available yet"; clicking cells moves the cursor; dragging
A1 to B3 selects it, and Shift + Delete erases it with all memory returned.
It found one bug, fixed: any key ended a selection, so Shift + Delete only erased
one cell. Now only movement keys end it.

## Milestone 5, step 1: formulas

A value entry (starting with a digit, `.`, `+`, `-`, `(`, `@` or `[`) is turned
into SynCalc's own formula tokens when you press Return, so it saves exactly as
SynCalc stores it (checked byte for byte against the Python codec for nine
formulas, including functions and @IF that step 2 will calculate).

- Operators: `+ - * / ^`, unary minus and plus, parentheses.
- References: `A1` moves with the cell (relative, as SynCalc stores it),
  `[A1]` is absolute. Columns A-DX, rows 1-255.
- A label or empty cell counts as 0.
- Divide by zero, overflow and similar fill the cell with E, and anything that
  uses an E cell is E too.
- A mistake (`+A1+`, `+(A1`, `+ZZ1`, `@FOO(1)`) shows "Syntax error" in red
  and leaves you in the editor to fix it.
- Return on a formula cell shows the formula again for editing.
- After each entry the sheet recalculates (by columns, top to bottom).
- Functions and @IF are accepted and stored, but show E until step 2.

tools/m5test.py: 15 entries display the right values; editing A1 recalculates
A3 and A4; formulas come back as text; six bad entries are rejected. Return
with a 15-cell recalc took about 52,000 instructions (around 0.1 s).
One bug found and fixed: evaluating moved the store's target cell, so the
formula was written into the last cell it referred to.

## Milestone 5, step 2: functions, @IF and recalc options

All 26 SynCalc functions work:

- Maths: @ABS @INT @LOG @LN @EXP @SQRT @SIN @COS @TAN @ASIN @ACOS @ATAN @PI.
  The OS has no trig or square root, so they are computed here: sine and cosine
  by reducing the angle to within 45 degrees and a Taylor series, arc tangent by
  argument reduction and a series, square root by Newton's method. Results agree
  with the manual's examples to its last printed digit.
- Statistics on ranges (blank and text cells ignored): @SUM @MIN @MAX @AVG @CNT
  @RNG, and SynCalc's sample statistics @MEAN = SUM/(CNT-1), @VAR, @SD.
  Arguments can also be lists: @SUM(A1:A5,C3,10).
- @FV @PMT @NPV and @LOOKUP(x,range,offset): the last number in the range not
  above x; the result is offset columns to its right (or rows below, for a range
  along a row). x below the first entry gives E.
- @IF condition THEN x ELSE y with = <> < <= > >=, AND, OR and NOT. AND binds
  tighter than OR, as in SynCalc, and conditions can be grouped in parentheses:
  @IF (A1>5 OR B1>5) AND NOT C1=0 THEN 1 ELSE 0.
- Nested @IF and expressions as function arguments are calculated properly.
  SynCalc 1985 shows E for these; such sheets still load there (a note for the
  manual).
- The branch of an @IF that is not taken cannot make the cell E:
  @IF B9=0 THEN 0 ELSE 1/B9 is 0 when B9 is 0.
- Entries can now be up to 120 characters (it was 40).
- An entry starting with ( or [ is now a value too, so (A1+A2)*2 and [A1]*3
  work without a leading +. Type " first for a label that starts with (.
- Speed: whole-number powers (A1^2) multiply instead of going through LOG and
  EXP, @SQRT starts Newton's method from a small table instead of LOG and EXP,
  and SUM/AVG/CNT skip the min/max comparisons. On the simulator this halved the
  estimated time for the speed test sheet (about 20 s, rough: the OS floating
  point routines are timed by estimate there). The Speed test item gives the
  real figure.

Recalculation, from the Global menu:

- Recalc now (or START): one pass over the sheet, as in SynCalc.
- Force recalc: also recalculates cells whose value is protected.
- Auto recalc On/Off: Off is SynCalc's manual mode; the status line shows
  "Recalc: Manual".
- By rows On/Off: order across the rows instead of down the columns
  (status line "Order: Rows"). Each formula is worked out once per pass, so as
  in SynCalc a formula that refers to a cell later in the order shows the old
  value until the next recalc.

Help > Speed test (empty sheet only): fills 200 rows with a number and nine
formulas (1,800 formulas: arithmetic, @SQRT, @SUM, @AVG, @IF, ^), times one
recalculation with the system clock and shows it on the status line.

Testing: tools/m5btest.py checks 82 formulas against Python, read to all ten
digits from the cell records (the encoder-test cases against the values SynCalc
1985 showed for them), plus 8 entries that must be refused. tools/m5ctest.py
checks the recalc order, manual mode, START, Force, the menu states and the
speed test sheet's values. The milestone 2 and 3 tests were brought up to date
(width keys are Ctrl+, and Ctrl+.; +A1 is now a formula) and pass again, and
the simulator's clock now ticks once a frame of CPU cycles.

## Clicking in the entry line

A press on the entry line puts the edit cursor under the pointer (past the end
of the text: after the last character). If you are not editing, it opens the
cell for editing first. Holding the button and dragging along the line moves
the cursor with the pointer. Typing inserts at the cursor and pushes the rest
right; Backspace and Ctrl+Delete close the gap. tools/m5dtest.py tests this.

## Milestone 6: SynCalc files

- File > Load...: asks for the file name (D1: and .SC are added if left out,
  so TAX1040 means D1:TAX1040.SC), then the cell to put the file's A1 at
  (A1 unless changed). Loading at A1 also takes the file's column widths,
  global format and recalc order and mode; loading elsewhere moves [absolute]
  references with the cells. Loading adds to what is on the sheet.
- File > Save...: asks for the name (the last one used is offered).
- Global > Erase sheet: asks first, then clears the sheet and its settings.
- Errors show in red: File not found, Disk full, Not a SynCalc file, The file
  ends too soon, Disk error nnn.
- The program now continues at $9000, above the window into VBXE memory
  ($9000-$9BFF, clear of the screen the OS keeps at $9C20 with BASIC on).

What was learned about SynCalc on the way (checked in SynCalc 1985):

- A label's overflow bit means "this label spills into empty cells to the
  right". SynCalc stores copies of the spilled text in those cells; loading
  removes the copies and saving makes them again. Labels without the bit are
  cut at their cell's edge. A new label longer than its column gets the bit.
- The saved sheet ends at the last column holding a real cell; a spilling
  label is cut off there.
- Values are not in the file; plain numbers get their value as they load, and
  the sheet is recalculated twice after loading, so formulas that refer ahead
  in the order are right straight away (SynCalc shows 0 until the next recalc).
- A cell showing E counts as 0 in other formulas, as in SynCalc: +A1+1 is 1
  when A1 is 1/0, and @CNT and @AVG count it. (Milestone 5 had E carry
  through; this matches SynCalc instead.)
- @LOOKUP walks the range while its numbers are not above x; a label ends the
  walk; if nothing was passed it uses the first entry (no E); the result is
  always offset columns to the right, also for a range along a row; offset 0
  gives the key itself.
- @IF (cond THEN x ELSE y), with the whole body in parentheses, is accepted.
- NOT is rewritten out of @IF conditions when saving (NOT a<b becomes a>=b,
  NOT (x AND y) becomes (NOT x OR NOT y)), so the file loads in SynCalc.

Testing: tools/m6test.py loads 47 SynCalc files (Brett's data disks, the
template disk, the three 50K DD sheets and the sheets SynCalc saved in the
encoder test) through File > Load, saves each through File > Save and compares
the result with the original byte for byte. The simulator gets a stand-in for
CIO that reads and writes a host folder as D1:.

## Milestone 7, step 1: formats, widths, Go to

Room for more code: overlays (src/ovl.asm). Code used by only one command
lives in VBXE memory (one 4K bank each from VRAM $08000) and is copied to
$9000-$9BFF when that command runs. Each overlay is put there while the
program file loads (it loads at $9000, then an INI segment copies it up).
Now overlays: file loading and saving, the speed test, and the step 1
commands. The main program ends at $7D1E.

Numbers are shown in every SynCalc format (src/numfmt.asm): fixed, floating,
scientific, engineering, dollars, commas, percent, the three sign styles,
margins and justification. All 101 cases of a reference sheet (21 formats x 5
values) were loaded into SynCalc 1985 and read off its screen; VBXE Sheet
shows every one the same, including SynCalc's rounding (it adds half a unit
with the OS's add, so 1234567.891 at 2 places shows 1234567.90).

Commands (they apply to the selected cells, or the cursor's cell):

- Format: Justify (L C R), Margin (0-7), Precision (0-10), Dollars, Commas,
  Percent, Number type (. fixed, F floating, S scientific, E engineering),
  Sign (- minus, ( parentheses, D DR/CR), Protect (V value, O entry),
  Unformat ($ , % V O). Letters as in SynCalc's / commands. Formatted cells
  keep their format when something new is typed into them; an empty cell can
  be formatted ahead of time.
- A cell protected against entry refuses new entries ("That cell is
  protected") and is skipped by Shift+Delete.
- Global > Format and Global > Unformat: the global format, and every cell
  not individually formatted, as SynCalc does.
- Command > Width (1-36) on the selected columns; Global > Width for every
  column without a width of its own. (Ctrl+, and Ctrl+. still work.)
- Command > Go to: type a cell address.

Menu letters changed so each item has its own: Format > Percent is R and
Protect is T (P is Precision); Command > Window is N (W is Width), added in step 3.

Testing: tools/m7atest.py (the 101 formats against SynCalc's screen),
tools/m7btest.py (every command through the menus, and a save/load round trip
of formats and widths).

### Fix: loading under SpartaDOS X sometimes failed

Reported on real hardware: under SDX a load sometimes said "The file ends too
soon" or left flashing garbage above and below the sheet. The mouse's timer
interrupt (mouse_irq, at $4BF8) kept running during disk calls. SpartaDOS X can
swap its own code into $4000-$7FFF while it works (banked memory), so an
interrupt landing then ran whatever was there, scribbling on memory and on the
file data; disk transfers also change AUDCTL, which made the timer fire about
four times as often. Now every disk call (cio1 in file.asm) switches the mouse
interrupt and the VBXE window off first and back on after (io_off / io_on in
mouse.asm). Erase sheet moved to the command overlay to make room.

## Milestone 7, step 2: Copy, Move, Insert, Delete (Edit menu)

Overlay OV_CMD2 (src/cmd2.asm), following SynCalc 1985's command reference:

- Copy: asks for the source (offered: the selection, or the cursor's cell;
  A1 or A1:B5) and the destination (a cell or a range). Every cell of the
  destination gets the whole source with its top-left there, contents and
  formats. Relative references stay relative, [absolute] ones stay put.
- Move: asks for the source and the top-left target cell. "No cell
  references are changed" (the manual): formulas move as they are. What was
  under the target is replaced; source cells left behind are cleared.
  Overlapping moves are safe.
- Insert / Delete: R row or C column, then which (offered: the cursor's).
  Cells after it move (by shifting the cell index, so nothing is copied);
  column widths move with their columns. Every reference in every formula
  is adjusted, each end of a range on its own: @SUM(A1:A5) becomes
  @SUM(A1:A6) after inserting row 3. A reference to a deleted row or column
  is left pointing off the sheet; the formula shows ??? across its cell and
  +??? when edited, as SynCalc does.

Testing: tools/m7ctest.py (copy to a range, [absolute] kept, block copy, move,
overlapping move, insert and delete of rows and columns with the formulas and
widths checked, ??? on screen).

### Key letters in red in dialogs

The letters that answer a dialog are drawn red, on whatever background they
sit on: Justify L C R, Number . F S E, Sign - ( D, Protect V O, Unformat $ , %
V O, the Global format letters, Insert/Delete R C, and Y / N on the Yes and No
buttons. In a string for scr_print, a $FE byte makes the next character a key
letter. Two palette entries were added for key letters on buttons.
tools/m7dtest.py checks the colours.

### Dollars and Percent replace each other

Format > Dollars on a cell showing percent (or Percent on one showing
dollars) now replaces it instead of adding to it. Commas still go with either.
A SynCalc file whose cells have both still loads and shows them both.

## Milestone 7, step 3: Titles, Window, Headings, Text overflow, Sort, / commands

Overlay OV_CMD3 (src/cmd3.asm) holds Titles, Window, Headings and Sort;
OV_EXP (src/expert.asm) the / command line; OV_MENU the menu data and the
About box (moved out of the main program to make room for the panes).

- **Command > Titles** (T): V fixes the columns left of the cursor, H the
  rows above it, B both, C cancels. Put the cursor just right of / below what
  should stay. Titles belong to the pane the cursor is in. Moving into the
  title area with the arrows works and shows those cells twice, as SynCalc's
  manual describes ("two column A's").
- **Command > Window** (N): S single, V side by side (the cursor's column
  starts the right pane), H one above the other (the cursor's row starts the
  lower pane, under its own column letters). Then S synched (side by side:
  same rows; one above the other: same columns) or I independent.
  SELECT, or a click in the other pane, moves the cursor there.
- **Command > Headings** (H): row numbers and column letters on or off
  (the menu shows On / Off). With them off the sheet gets one more row.
- **Global > Text overflow** (T, On / Off): with it off, labels typed from
  then on stay inside their cell (SynCalc's bounded text mode). Labels
  already entered keep how they were. Not saved in the file (SynCalc
  doesn't either).
- **Command > Sort** (S): A ascending or D descending, the cells to sort
  (offered: the selection), the column to sort on, and the top-left cell for
  the results. The rows are written there in order as values (formulas
  become their results). Order: blanks, numbers, then labels by their
  characters (capitals before small letters); equal keys keep their order.
  Labels are compared on their first 15 characters. Results that would land
  on the cells being sorted are refused.
- **The / command line** (Command > Command line, or / on the sheet): the
  expert user commands from SynCalc's command reference, e.g. /FP3 A1:D10,
  /FW12 B:D, /FGW12, /C A1 B1:D1, /M A1:B2 D5, /IR 20, /DC B, /GD10,
  /SAA1:D10 A F1, /WVS, /TB, /H, /RM, /RA, /RF, /R, /B, /O, /E A1:B5, /E#,
  /LLW A1 D1:FILE, /LSW D1:FILE. Each runs the same command the menus do,
  with the line's parameters as the answers; a range given to a Format
  command is used as the selection and the cursor goes back afterwards.
  SynCalc's special characters work in the parameters (manual p. 124/125):
  ; is the cursor's cell (/E;), ! the lower-right cell of the sheet (/G!)
  and # the whole sheet (/F$#). The lower-right cell is the corner of the
  area used since the sheet was last erased.
  Unknown commands, or missing parameters, say "Illegal command". DIF, text,
  printing, Use labels and the disk commands said "Not available yet" at this
  step; all of them were added in milestones 8 to 10.

Testing: tools/m7etest.py (headings, titles while scrolling, both kinds of
window with SELECT and a click, synched scrolling, text overflow on and off,
sort both ways with blanks, negatives, capitals and small letters, a formula
and equal keys, the overlap and column checks, and 26 / commands).

## Milestone 8, step 1: file picker, Delete and Rename, Quit only when unsaved

Overlay OV_PICK (src/pick.asm).

- **File > Load / Save** open a box listing the files on the drive (.SC
  files), read from DOS's directory listing: MyDOS / DOS 2 lines and
  SpartaDOS X lines (asked for in the short form; the long form is
  understood as well). Volume, subdirectory and free-sector lines are
  skipped. Up to 64 files, 48 at a time in four columns (Ctrl+right scrolls).
  - Ctrl + arrows, or a click, choose a file; its name goes into the Name
    line. Return (or a second click on the same file) takes it.
  - The Name line can be typed as before (D1: and .SC are added if left
    out). Typing a drive alone, such as D2:, and Return lists that drive.
  - Save asks "Replace this file?" when the file is already there.
- **File > Delete file / Rename file** use the same box, listing every
  file. Delete asks first; Rename then asks for the new name. Also as / commands:
  /LDW D1:NAME and /LRW D1:OLD NEW (worksheet files).
- **Quit** (Esc or File > Quit) only asks when the sheet has changes that
  are not saved. Any change to a cell, a width or the global format counts;
  saving, loading into an empty sheet and Global > Erase sheet clear it.
  (Loading into a sheet that already has cells makes a mixture that has not
  been saved, so that counts as a change.)

Testing: tools/m8atest.py (list contents, Ctrl+arrows, a click and a second
click, Replace Y/N, another drive, Delete, Rename, an SDX-style listing,
/LRW and /LDW, Quit with and without unsaved changes). The simulator's
disk stand-in now answers directory, GET RECORD, delete and rename.

Fixed while testing: Sort kept its keys in VRAM bank $0F, which the new
picker overlay now uses; after a sort, File > Load could crash. The keys are
in bank $07 now, and the build stops if overlays ever reach the cell index.

### Changed at Brett's request (after testing step 1 under SpartaDOS X)

- **Folders.** The picker lists subdirectories, shown as NAME>, and goes into
  one with Return or a second click; "< up" (first in the list) goes back.
  MyDOS marks a subdirectory with ':' before its name and SpartaDOS X (short
  listing) with an inverse DIR; the long SDX listing's <DIR> is understood
  too. Paths are written with > , which both DOSes accept
  (D1:GAMES>OLD>FILE.SC). Under SpartaDOS X, "< up" from the directory the
  program started in adds < (its parent, D1:<); MyDOS has no parent above
  the top, so "< up" is not offered there. The box opens in the directory
  of the last file used. A name typed without a device goes in the directory
  listed. Typing a folder ending in > (or : or <) and Return lists it.
- **Delete and Rename are in the picker:** Ctrl+D deletes and Ctrl+R renames
  the file on the Name line; the box stays open and lists the directory
  again. They are no longer on the File menu (/LDW and /LRW still work).
- **Key names in the hints** (Ctrl+arrows, Return, Esc, Ctrl+D, Ctrl+R) are
  white on red. scr_print takes $FD around text to draw it that way.
- Load and Save list only .SC files (and folders); the listing is read as
  *.* so that folders appear.
- Fixed: the second click on an entry now goes into a folder rather than
  trying to load it.

Testing: tools/m8atest.py also covers folders two deep, "< up" by key and by
mouse, the box reopening where it was, SDX's short and long listings with
"< up" from the start, Ctrl+D / Ctrl+R in the box, and the red key names.
The simulator's disk stand-in now has folders (paths with > and <).

## Milestone 8, step 2: DIF and text files

Overlay OV_DATA (src/dif.asm). Overlays now live from VRAM $02000 (one 4K
bank each, nine so far); Sort's keys moved to bank $0F.

Checked against files SynCalc 1985 wrote from the same sheet (tools/ref/SC_*):

- **Data > Save DIF**: order (R or C), the range, then the file (.DIF added).
  SynCalc's layout exactly: TABLE / VECTORS / TUPLES / DATA header, then
  -1,0 BOT for each group, -1,0 EOD at the end. **R makes each column of
  the range a group** (and C each row) - that is what SynCalc does, whatever
  the letter suggests. Numbers are written in the OS's own form (12.5,
  1E+10, 1.0E-03), an E cell as 0, labels and blank cells as 1,0 "text" /
  "". (SynCalc 1985 itself writes 0 for every number it did not get from a
  DIF load - a bug, checked by typing numbers in; VBXE Sheet writes the
  values, as SynCalc's manual says it should.)
- **Data > Load DIF**: order, operation, the cell for the top-left, then the
  file. R and C mean the same as when saving, so a file comes back as it was
  saved with the same letter. Operations: O (or 0) overlay, + add,
  - subtract, * multiply, / divide; for the arithmetic ones an incoming
  number is combined with the cell's value (a blank or label counts as 0)
  and the result is a constant; dividing by 0 gives E (kept as the formula
  1/0, so it stays E). An incoming label replaces the cell whatever the
  operation; an incoming "" leaves the cell alone. Cells protected against
  entry are left alone. Labels from a DIF file do not run on into the next
  cells (as in SynCalc). The sheet is recalculated afterwards.
- **Data > Save text**: the range, then the file (.TXT added): each row as
  the screen shows it (formats, widths, margins), ending with Return, for
  AtariWriter. With headings on, the column letters come first and each row
  starts with its number (3 wide); a row with nothing in the range is just
  its number. Matches SynCalc's files exactly.
- The picker lists .DIF or .TXT files for these.
- / commands: /LLDR0 A1 D1:NAME (order, operation, cell, file),
  /LSDR A1:C4 D1:NAME, /LST A1:C4 D1:NAME, and /LDD /LDT /LRD /LRT for
  deleting and renaming data and text files.

Also changed to match SynCalc's screen (seen while checking these files):

- A number too wide for its cell, or an error, is drawn as a space and
  then > or E across the rest of the cell (" >>>>>>>>", " EEEEEEEE"),
  not right across it.
- A label too long for its cell that does not run on shows its end when
  it is right-justified (SynCalc's default), its middle when centred.

Testing: tools/m8btest.py (Save DIF R and C, Save text with and without
headings, empty rows, Load DIF R and C overlay, the four operations,
dividing by 0, the / commands).

## Milestone 8, step 3: printing

- **Command > Print** (/PW range, /PC range): W prints the range as the
  screen shows it, exactly as Data > Save text writes it (column letters
  and row numbers when headings are on); C prints the contents: one line
  for each cell in the range that holds something, row by row, with its
  address and then what was typed, as the entry line shows it
  (A1    NAME / C1    +B1*2). Both go to P:. "Printed" when done;
  "Printer error 138" (or the number) if the printer is off or not there.
  /PW# prints the whole sheet. SynCalc's own contents listing could not be
  captured (the emulator here has no working printer), so its layout may
  differ.
- **Printer codes in labels**, as SynCalc allows: while typing a label,
  Shift+Esc puts in the Escape character and Ctrl+letter its control
  character (Ctrl+O is 15, condensed print on Epson-style printers). They
  show as Atari graphics characters on screen and go to the printer as they
  are. Put the code in a left-justified label in the first column of the
  range printed. Confirmed on hardware:
  - Epson-compatible: Ctrl+O (character 15) condensed, Ctrl+R (18) normal.
  - Atari XMM801 (Atari 825 codes): Shift+Esc then Ctrl+T (Esc 20)
    condensed, Shift+Esc then Ctrl+S (Esc 19) normal. On it Ctrl+O is
    underline on (Ctrl+N off).
- Room: the dialogs and CIO call that overlay OV_DATA uses (src/dlgres.asm)
  moved into the main program.

Testing: tools/m8ctest.py (Print W with and without headings against
SynCalc's text, Print C, printer not ready, /PW /PC /PW#, Shift+Esc and
Ctrl+O typed into a label reaching the printer). The simulator collects
what goes to P: in vbxesim.PRINTED.

## Milestone 9, step 1: dialog wording, "Working...", the printer setting

At Brett's request:

- **Choices in the dialogs start with a capital** after their key letter,
  in every dialog: "L Left   C Centre   R Right", "A Ascending",
  "W The worksheet", ..., and in the file picker's hints (Choose, Cancel,
  Delete, Rename). The key letters keep their colours.
- **"Working..."**: after a file has been read, while the sheet is put
  together and recalculated, the status line says Working... (as SynCalc),
  then Loaded. Data > Load DIF does the same before its recalculation.
- **Printer setting**: Options > Atari printer codes (On / Off). Off: Epson
  codes; On: the XMM801 / Atari 825 codes. Command > Print now also asks
  the size: N Normal or S Small (condensed). Small sends the printer's
  condensed code before the printout and its normal code after it (Epson
  SI ... DC2; Atari Esc 20 ... Esc 19), so no codes are needed in labels
  (they still work). The / commands /PW and /PC print normal size. The
  setting is kept between runs in the settings file (step 2).
- To make room, the file output routines of OV_DATA moved into the main
  program (src/dlgres.asm).

Testing: tools/m9atest.py (dialog wording, Loading / Working... / Loaded),
tools/m8ctest.py (small print with Epson and Atari codes, the option).

### Changed at Brett's request: Quit always asks

Esc on the sheet (or File > Quit) now always shows the Quit box, since Esc is
easy to press by accident:

- Saved: "Quit to DOS? / Your sheet is saved." with Yes / No (No to start
  with).
- Not saved: "Quit to DOS? / Your sheet is not saved." with **Save**,
  **Quit** and **Cancel** (Cancel to start with; S, Q, C or Esc, a click,
  or Return on the highlighted one). Save opens the Save box and quits once
  the sheet is saved; if the save is cancelled or fails, the program stays.
  Quit leaves without saving.

The three-button box lives in the menu overlay (src/about.asm).

## Milestone 9, step 2: the settings file and Help > Keys

Overlay OV_HELP (src/help.asm).

- **Options > Save settings** writes D:VBXESHT.CFG (D: is DOS's default
  drive and directory: under SpartaDOS X the directory the program was
  started from, under MyDOS the top of drive 1). It holds key click, Atari
  printer codes, text overflow, automatic recalculation, by rows / by
  columns, headings, and the last file name (the file box opens in its
  folder). The program reads it when it starts; without it (or with a file
  that is not its own) it starts as before. 52 bytes: "VBXS", version 1,
  the six settings (0 / 1), the name's length and the name.
- **Help > Keys**: a page of the keys (key names in white on red, as in the
  file box); any key or a click closes it.

Testing: tools/m9btest.py (the Keys page and closing it; saving the
settings, the file's bytes, starting again with them, a foreign file and
no file).

## Milestone 10, step 1: Use labels

Overlay OV_LBL (src/lbl.asm), following SynCalc's manual (p. 90 and 123).

- **Command > Use labels** (U), or **/U cell**: the row and column through
  that cell hold the labels. Then a formula can name a cell by its column
  label and row label joined with an underline: with JAN in B1 and SALES in
  A2 (labels at A1), `+JAN_SALES-JAN_COST` is entered as `+B2-B3`. As in
  SynCalc the labels are only for typing; the formula is stored, and shown
  when edited, with cell addresses.
- Works anywhere a reference does: ranges (`@SUM(JAN_PROFIT:FEB_PROFIT)`)
  and absolute references (`[FEB_SALES]`).
- Capitals and small letters match each other; spaces around a label in its
  cell are ignored; labels may have digits in them (Q1_SALES).
- A label that is not there: "Label not found", and you stay in the editor
  with the entry as typed.
- The dialog offers the label cell (or the cursor's); an empty answer turns
  labels off. Global > Erase sheet turns them off too. Not saved in the
  file (SynCalc doesn't either).
- Room: the display list no longer starts on a page boundary (it only has
  to stay inside one 1K block), which gave the main program about 300
  bytes more; the build checks it.

Testing: tools/m10atest.py (the manual's SALES / COST example, small
letters, a range, an absolute reference, editing shows addresses, a label
not found, a label entry left alone, " Q1 ", /U at another cell, turning
labels off, Erase sheet). tools/m4test.py no longer has a dimmed menu item
to click; it clicks Use labels and checks its dialog opens instead.

## Milestone 10, step 2: faster multiply and divide

src/fp.asm replaces the OS's FMUL and FDIV for everything VBXE Sheet
calculates. Help > Speed test measured 27 s on real hardware, and counting
the calls showed most of it was the OS math pack's multiply (about 10,000
cycles) and divide (about 17,000).

- Same numbers in, same numbers out: Atari BCD in FR0 and FR1, the result in
  FR0 truncated to ten digits (as the OS does), C set on overflow or divide
  by zero, FR1 left alone.
- Multiply: the operand with fewer bytes is the multiplier; multiples of the
  other (only up to the largest digit needed) are added a digit at a time,
  units and tens separately, then tens * 10 + units. About 3,300 cycles for
  two full ten-digit numbers, much less for short ones such as 1.05.
- Divide: long division a digit at a time against tables of the divisor
  times 1-9 and 10-90. About 7,800 cycles.
- Room: the code sits at $9C40-$9FFF, the OS screen's memory when BASIC is
  on, which nothing uses while VBXE Sheet has the display. It loads there,
  is kept in VBXE memory at once (INI), and is copied back when the program
  starts; quitting reopens E:. Its work areas (145 bytes) are in the main
  program.
- The mouse interrupt now clears decimal mode first, as an interrupt can
  arrive in the middle of a decimal calculation.

**FPTEST.XEX** (test/fptest.asm, needs no VBXE): runs 2,000 random
multiplies and 2,000 divides through both the OS and the new routines and
counts any that differ in any byte or in the error flag (showing the first
three), then times 500 of each in frames. Run it on the real machine: it is
the check that the OS really truncates as assumed here.

Testing: tools/fptest.py (6,000 random cases against exact arithmetic
truncated to ten digits, plus zero, divide by zero, overflow, 1/3 and
10*10); every earlier test passes unchanged, including the 82 formula
values and 101 number formats checked against SynCalc. On the simulator
the Speed test's own code (now including multiply and divide) is 18.9M
cycles, with the remaining OS calls (mostly 3,559 adds) on top.

Real hardware (Brett, 2026-11-07): FPTEST found 0 differences in 2,000
multiplies and 2,000 divides. 500 of each took, in frames: multiply OS 217,
new 93; divide OS 321, new 216. Help > Speed test went from 27 s to 16 s.

## Milestone 10, step 3: entry-line colours, dragging past the edge

- **The entry line changes colour while you type**, as SynCalc colours its
  entry windows: light blue for a label, light green for a number or
  formula (decided by the first character, as the status line's Label /
  Value is), and the usual blue when you are not typing. ATTR_ENTRYL and
  ATTR_ENTRYV, palette entries $0F / $10 (and $1F / $20 for the pointer
  over them).
- **Dragging past the edge scrolls the sheet.** With the button held after
  a press on the sheet, holding the pointer on the column letters (or
  above), below the last row, on the row numbers (or the screen's left
  column) or on the pane's rightmost column moves the cursor that way every
  4 frames (15 cells a second), so the sheet scrolls and the selection
  grows, even while the mouse is still (drag_edge, called on every pass of
  the main loop). Corners go both ways. It works in either pane of a split
  window.
- Room: the start-up code (font, XDL and palette loading, and the palette
  table) moved to an overlay, OV_INIT, run once at the start; that gave the
  main program about 330 bytes.

Testing: tools/m10ctest.py (the colours for a label, a formula, Esc,
entering, editing a number, a quoted label; a drag held below the sheet,
still scrolling while held, stopping inside it, the right edge, the
up-left corner back to A1, the selection kept after the release, nothing
without a drag). Every earlier test passes.

The light blue and light green, and dragging past the edge, were confirmed on
real hardware (Brett, 2026-11-07).

## Milestone 10, step 4: cell point mode

SynCalc's two ways of typing a number or formula (manual p. 31), with the
entry line coloured to match:

| Entry line | Mode | Ctrl+arrows |
| --- | --- | --- |
| light blue | a label | move along the line |
| light green | number or formula, **point mode** (status "Point") | move the sheet cursor; the cell's address goes into the entry |
| teal | number or formula, **edit mode** (status "Value") | move along the line |

- A new number or formula starts in point mode; Return on a filled cell
  starts in edit mode. The **Atari key** (Inverse on the XL/XE) switches
  between them at any time.
- Pointing: the first Ctrl+arrow puts the address of the next cell at the
  edit cursor; each further one replaces it. Typing anything else (an
  operator, say) keeps that address and puts the cursor back on the cell
  being entered, so the next Ctrl+arrow starts from there again - as in
  the manual's example: + Ctrl+up Ctrl+up - Ctrl+up Return gives +B2-B3.
  (SynCalc's manual doesn't say where the second pointing starts; starting
  again from the cell being entered is how Lotus-style point mode works.)
- The mouse: a click on a cell while typing a formula points at it (and
  switches to point mode); a click on the entry line switches to edit mode
  with the edit cursor there.
- Esc or Return always put the cursor back on the cell being entered.
- Room: the blank ANTIC display list is now three blank lines and a jump
  that waits for the next frame (the rest of the screen stays blank, and
  ANTIC does even less DMA); the palette table is back to 256 bytes (the
  unused "pointer" attribute $89 is gone), as the loader counts in X.

Testing: tools/m10dtest.py (the manual's +B2-B3 example by keys, a move
replacing the address, the cursor coming back, Return storing in the entry
cell; the Atari key both ways; Return on a formula in edit mode, then
pointing and Esc; labels unaffected; @SUM(A2:B3) by two mouse clicks; a
click on the entry line). m10ctest now expects teal for Return on a number.

## Milestone 10, step 5: add and subtract - measured, left to the OS

FPADD.XEX on the real machine (2026-11-07):

- **The OS's add does not round.** 1234567.89 + .005 = 1234567.89; 1 - 1E-10
  = 1; 2.1 - 2 = .1. The smaller operand is shifted right by whole bytes
  and what falls off is dropped. src/fpadd.asm, written that way, matched
  the OS in 2,000 adds and 2,000 subtracts with 0 differences.
- **But it is no faster**: 500 adds took 16 frames with the OS and 16 with
  ours, so the OS's add is already quick and replacing it gains nothing.
  The main program keeps the OS's FADD/FSUB; fpadd.asm stays for FPADD.XEX.
- **The emulator's built-in OS (AltirraOS) does round**, which is why SynCalc
  read off in the emulator showed 1234567.891 at two decimals as .90. On a
  real Atari SynCalc and VBXE Sheet both show .89. The simulator now models
  the real OS's add (tools/vbxesim.py), and tools/m7atest.py expects .89 for
  those formats, with a note.

Kept from this step: the arithmetic's work areas (scratch within one call)
moved out of the main program - the 108-byte table to the top of the
overlay area ($9B90; every overlay now has to end below it) and the rest
to the OS's display list at $9C20-$9C3F (unused while VBXE Sheet has the
display; quitting reopens E:, which rebuilds it) - and the no-VBXE message
moved into the set-up overlay (the last segment at OVL, so still there when
there is no VBXE). That leaves about 250 bytes free in the main program.

Where the Speed test's time goes now (simulator counts): divide is the
largest part (about a third), mostly from @SQRT, which uses four divides
per square root; then the evaluator itself; multiply; and the OS's add.

Also in 10e (Brett): the Use labels message reads "Labels: Column A, Row 1"
(column first, as in JAN_SALES and A1, with capitals), and the dialog asks
"Use the labels in the Column and Row of cell:".

## Feature inventory check (2026-11-07)

tools/m10ftest.py types every expert-user command from SynCalc's manual
pages 116-123 (FORMAT PRECISION onward) as the manual's own example and
checks its effect: /FP /F. /FF /FS /FE /F- /F( /FD, every /FG type (L C R M
V O $ , % P . F S E - ( D), every /FUG type, /FGW, /E#, /R /RF /RA /RM /RC
/RR, /O /B, /FW, /FU, /C (a column segment to a block of columns), /M, /IR
/IC /DR /DC, /E range, /G, /PW /PC, /SAA1:A3 A A20 (as printed, no space
after SA), /WHS /W, /TB /T, /H, /U B2. 63 checks, all pass. With Use labels
built, every SynCalc function, format, command and recalc option is in
VBXE Sheet: all are version 1.

## The reference sheet (REF.SC)

tools/mkref.py builds REF.SC: inputs in B3:B10, D3:D12 and F3:G8, then 72
tests in A14:B85 (column A says what, column B the formula) covering every
operator, every function, @IF with each comparison and AND/OR, list
arguments, labels and an E cell inside ranges. Results show in scientific
notation with 9 significant figures. Load it in SynCalc and in VBXE Sheet on
the same real machine, save each as text (/LST A1:G85 file), and compare.
Rows worth watching: 1-1/3-2/3 is 3.4E-09 with the real OS's add (it drops
the last byte of 1/3 when aligning); 1E-50*1E-50 (1E-100) is below the OS's
range, and VBXE Sheet currently shows its exponent as "-:0".

## Milestone 10, step 6: more accurate functions

REF.SC on the real XL showed VBXE Sheet's trig, @FV and @PMT a few units
off in the 9th figure (SynCalc too, by less). The cause, found with
tools/trigacc.py (the simulator's add, multiply and divide are now the real
OS's, byte for byte): **"1 minus a little" loses two figures** with the OS's
add - it drops the last byte of the smaller number when lining it up, and
the result, below 1, gets a zero byte at the end (1 - .068 keeps 8
figures). Also, a number from 1 to 9.99 keeps only nine figures (its first
byte is 01-09). Rewritten so neither happens:

| Function | Was | Now |
| --- | --- | --- |
| sin r | r * (1 - z/6 + ...) | r - r z Q(z) |
| cos r | 1 - z/2 + ... | .5 + (.5 - z Q(z)) |
| atan x | x * (1 - z/3 + ...) | x - x z Q(z) |
| pi/2 - y (atan above 1) | pi/2 - y | (pi/4 - y) + pi/4 |
| x sqrt3 - 1 (atan) | x sqrt3 - 1 | (x sqrt3 - .5) - .5 |
| 1 - x^2 (asin) | 1 - x^2 | .5 + (.5 - x^2) |
| acos x | pi/2 - asin x | atan(sqrt(1 - x^2) / x), pi minus it for x < 0 |
| sqrt step | (y + a/y) / 2 | y + (a/y - y) / 2 |
| @FV, @PMT growth | e^(n ln(1+i)) | (1+i)^n by multiplying when n is a whole number below 10000 and 1 + i is exact; the series otherwise |
| @PMT | 1 - (1+i)^-n | .5 + (.5 - (1+i)^-n) |

Error in the 9th figure over 300 random arguments each, before -> after
(mean / worst): SIN 3.3/10 -> 0.1/1.6, COS 3.7/9.9 -> 0.1/1.6, TAN 1.5/8.2
-> 0.3/1.0, ATAN 1.2/14 -> 0.6/3.3, ASIN 2.6/17 -> 0.7/4.7, ACOS 1.9/13 ->
0.6/4.9, SQRT up to 4 -> under 0.5. REF.SC rows: SIN, COS, TAN, ASIN, ACOS,
ATAN, PMT(1000,.1,12) and PMT(AMT,RATE,TERM) now show the true value;
FV(1000,.1,12) shows 21384.2837 (as SynCalc), FV(AMT,RATE,TERM) 18977.1263
(true 18977.1265, SynCalc 18977.1262).

Also: multiply and divide give 0 below 1E-98 (SynCalc shows 1E-50*1E-50 as
0). Whole-number powers (^) and @FV/@PMT terms now go up to 9999 by
multiplying (they stopped at 99). Kept on purpose: ^ with a whole-number
power multiplies (2.5^2 = 6.25; SynCalc 6.2499999, and (-3)^2 = 0.000001 in
SynCalc); list arguments (@SUM(D3:D5,B3,10); SynCalc E).

## Version 1.0

Help > About now reads "VBXE Sheet  Version 1.0". doc/screenshots
holds the manual's ten screenshots (tools/shots.py and shots2.py make them
in the simulator, which draws the same screen as the VBXE).

The program is now built as VBS.XEX (was VBXESHEET.XEX), a name that fits
DOS's 8.3 limit. Tests take the file names as arguments: build/vbs.xex and
build/vbs.lab.

## Folders in the file picker (added for Version 1.0)

Asked for by Brett.

- **Ctrl+N: New folder.** In the file box (Load, Save and the others), Ctrl+N
  asks "New folder name:" and makes it in the directory listed, with XIO 42
  (MKDIR, the same on SpartaDOS X and MyDOS). The list is read again, so
  the new folder shows as NAME>; Return on it goes in, ready to save there.
- **Ctrl+D on a folder removes it, only if it is empty.** With a folder on
  the Name line (NAME>, chosen or typed), Ctrl+D lists that folder first;
  if anything is in it the status line says "Folder not empty" and nothing
  is done. If it is empty it asks "Delete this folder?", then removes it:
  SpartaDOS X with XIO 43 (RMDIR), MyDOS with XIO 33 (DELETE). The check
  comes first because MyDOS is not relied on to refuse a full folder.
  Afterwards the box lists the directory the folder was in. Ctrl+D on a
  file deletes the file, as before.
- The second hint line now reads: Ctrl+D Delete, Ctrl+R Rename, Ctrl+N New
  folder (the "Folders end in >" note made room).
- Room: the picker's buffers (cdir, spec, qbuf, ebuf2) moved into savebuf,
  past the file names, and the picker overlay may now run to the end of
  the overlay area ($9BFF): it does no multiply or divide, so it can share
  the fast multiply's work area, which every overlay copy overwrites anyway.

Testing: tools/m10gtest.py, under MyDOS and SpartaDOS X directory listings:
Ctrl+N makes a folder at the top and one inside another; Ctrl+D on a folder
with something in it is refused (the simulator's MyDOS DELETE removes a
folder whether it is empty or not, so this proves the check); N keeps an
empty folder, Y removes it with the right XIO; Esc makes nothing; a save
into a new folder works. The simulator now handles XIO 42 and 43. Every
earlier test passes.

## Save CSV and the mouse port (requests from AtariAge, added for Version 1.0)

- **Data > Save CSV** (C): asks the range, then the file (.CSV; the file
  box lists only .CSV files), and writes each row of the range as a line
  of comma-separated fields ending CR LF, for Excel, LibreOffice and
  Google Sheets. Numbers are the OS's text for the value (all ten digits,
  whatever the cell's format: 12.5, .5, 1E+20, -1.0E-03); formulas are
  written as their values; labels go in double quotes with a quote doubled,
  control and cursor characters as spaces; an error cell is #VALUE!; a
  blank cell is empty. The code is in OV_HELP (help.asm: x_cask, x_csv,
  ccell): OV_DATA had 33 bytes left. ask_rng4 still writes its answer to
  yc1..yr2, OV_DATA's addresses, which are unused space in OV_HELP.
- **Options > Mouse: Port 2 / Port 1** (M): mport (help.asm) patches the
  mouse interrupt's four LSRs into NOPs (port 1's lines are PORTA's low
  half) and the button read from TRIG1 to TRIG0, between SEI and CLI; Off
  puts them back. It is kept in the settings file, now version 2 (53
  bytes: the mouse port is the last byte). A version 1 file from an earlier build is
  still read, with the mouse in port 2.
- Room: the main program has 3 bytes left ($7FFD). The picker's texts were
  shortened to fit the CSV mode ("< up" entry 5 bytes, "File locked",
  "New name:").
- The manual's Getting started said the mouse goes in port 1; it is port 2
  by default, now corrected.

Testing: tools/m10htest.py: the CSV of a sheet with labels (one holding
quotes and a comma), numbers, formulas, an error and blanks, byte for
byte and read back by Python's csv reader; a single blank cell; only .CSV
files listed; Replace asks first; a disk error reported. The mouse: port 2
at the start, the menu item On and the code patched, port 1's lines and
button read and port 2's ignored, saved and read back at start-up, Off
again, and an earlier (version 1) settings file still read. tools/m9btest.py
now expects the 53-byte version 2 file. Every earlier test passes.

### Options menu wording (Brett's request)

The two Options settings now show their choice instead of On / Off:
"Printer codes: Epson" / "Printer codes: Atari" and "Mouse: Port 2" /
"Mouse: Port 1". A state item in menudata.asm now carries its own two texts
(for its variable not 0, and 0) after the variable's address; genmenus.py
gives the other state items " On" / " Off" (shared mst_on, mst_off), and
the main program's s_on / s_off are gone (6 bytes back: 9 free now).
Tested by tools/m10htest.py (both wordings, before and after choosing)
and m5ctest.py (Auto recalc On, By rows Off); every test passes.

## Stripes above and below the screen during disk access (fixed after Version 1.0)

Brett saw stripes of garbage above the menu bar and below the status line
while a file loaded or saved. Two changes:

- **ANTIC's display list moved to $9C00.** It was at $7FF1, inside
  $4000-$7FFF, where SpartaDOS X and RAM disks switch extended memory banks
  in during disk access; when ANTIC saw the bank it read a different display
  list and drew garbage in the borders, where the VBXE overlay is off. The
  six bytes (3 blank lines, JVB) are now copied to ANTIC_DL = $9C00 by
  xdl_load in the init overlay: outside the banked window, past the
  overlay area ($9000-$9BFF) and below the multiply's work areas at $9C20.
  This was the fix that worked on real hardware.
- **The XDL ends with the overlay off.** It used to end on the text entry,
  and the card keeps the last mode to the end of the frame; it now adds an
  OVOFF | END entry. The simulator (vbxesim.render) now draws that
  continuation as the card does.

Testing: tools/m11atest.py (borders blank on the sheet, after a save, and
with text in the VRAM rows after the screen; the display list at $9C00,
outside $4000-$7FFF and intact after a save). Every earlier test passes.
