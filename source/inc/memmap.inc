; ---------------------------------------------------------------------------
; memmap.inc - VBXE Sheet memory map (milestone 1)
;
; CPU (64K XL/XE, BASIC off)
;   $0080-$0095   zero page used by VBXE Sheet
;   $0600-$06EF   visible-column tables (view.asm)
;   $3000-$7FFF   program code and data (above MEMLO under MyDOS and SDX)
;   $8000-$8FFF   MEMAC A window: 4K view into VBXE VRAM, bank set per access
;   $9000-$BFFF   free (ANTIC blank display list lives in program data)
;
; VBXE VRAM (512K)
;   $00000-$000FF  XDL (extended display list)
;   $00800-$00FFF  font, 256 chars x 8 bytes (CHBASE = 1)
;   $01000-$01EFF  text screen, 80 x 24 cells x 2 bytes (3,840 bytes)
;   $02000-$0EFFF  overlays, one 4K bank each (ovl.asm)
;   $0F000-$0FFFF  sort keys (Command > Sort)
;   $10000-$1FEFF  cell index: 2 bytes per cell, 128 x 255 (store.asm)
;   $20000-$7FFFF  cell heap: 16-byte paragraphs, 384K
; ---------------------------------------------------------------------------

PROG_START  = $3000

; zero page
VB          = $80       ; 2 bytes: VBXE base + $40
PTR         = $82       ; 2 bytes: destination pointer
SRC         = $84       ; 2 bytes: source pointer
TMP         = $86       ; 4 bytes scratch
CUR_ROW     = $8A       ; print position
CUR_COL     = $8B
CUR_ATTR    = $8C
NUM         = $8D       ; 2 bytes: number being printed
ROWCNT      = $8F       ; row counter for drawing loops
MP          = $90       ; 2 bytes: open menu data
IP          = $92       ; 2 bytes: menu item
SV          = $94       ; 2 bytes: save-area pointer

; MEMAC window
WIN         = $8000     ; CPU address of the window
WIN_SIZE    = $1000

; VRAM addresses
XDL_VRAM    = $000000
FONT_VRAM   = $000800
SCR_VRAM    = $001000

; banks (4K each) and CPU addresses inside the window
XDL_BANK    = XDL_VRAM / WIN_SIZE
FONT_BANK   = FONT_VRAM / WIN_SIZE
SCR_BANK    = SCR_VRAM / WIN_SIZE
XDL_CPU     = WIN + (XDL_VRAM & (WIN_SIZE-1))
FONT_CPU    = WIN + (FONT_VRAM & (WIN_SIZE-1))
SCR_CPU     = WIN + (SCR_VRAM & (WIN_SIZE-1))

; screen geometry
SCR_COLS    = 80
SCR_ROWS    = 24
SCR_PITCH   = SCR_COLS * 2

ROW_MENU    = 0         ; menu bar
ROW_ENTRY   = 1         ; cell address and contents
ROW_COLHDR  = 2         ; column letters
ROW_SHEET   = 3         ; first sheet row
SHEET_ROWS  = 20        ; rows 3-22
ROW_STATUS  = 23        ; status line

ROWNUM_W    = 4         ; width of the row-number column
DEF_COLW    = 9         ; default column width (SynCalc)
MAX_COLW    = 36
SHEET_COLS  = 128       ; A-DX
SHEET_ROWN  = 255       ; rows 1-255
STORE_K     = 383       ; free cell heap at start, in K (set by store_init)
