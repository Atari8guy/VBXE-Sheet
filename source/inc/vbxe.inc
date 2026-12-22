; ---------------------------------------------------------------------------
; vbxe.inc - VBXE FX 1.2x register offsets and XDL bits
;
; All registers are addressed through the zero-page pointer VB, which holds
; the card's base + $40 ($D640 or $D740, found by vbxe_detect):
;       ldy #VB_xxx
;       sta (VB),y
; ---------------------------------------------------------------------------

; write registers (offset from base+$40)
VB_VIDEO_CONTROL = $00  ; bit0 XDL enable, bit1 xcolor, bit2 no_trans
VB_XDL_ADR0      = $01  ; XDL address in VRAM, 19 bits
VB_XDL_ADR1      = $02
VB_XDL_ADR2      = $03
VB_CSEL          = $04  ; palette colour index
VB_PSEL          = $05  ; palette number (0-3)
VB_CR            = $06  ; red
VB_CG            = $07  ; green
VB_CB            = $08  ; blue (writing it advances CSEL)
VB_BL_ADR0       = $10  ; blitter list address (milestone 4)
VB_BL_ADR1       = $11
VB_BL_ADR2       = $12
VB_BLITTER_START = $13
VB_MEMAC_CTRL    = $1E  ; MEMAC A: bits 7-4 window address, bit3 CPU (MCE), bit2 ANTIC (MAE), bits1-0 size
VB_MEMAC_BANK    = $1F  ; MEMAC A: bit7 enable, bits 6-0 bank

; read registers
VB_CORE_VERSION  = $00  ; $10 = FX core
VB_MINOR_REV     = $01  ; $2x = FX 1.2x

; video control
VC_XDL_ENABLE    = $01

; MEMAC sizes
MEMAC_4K         = %00
MEMAC_ANTIC      = %0100        ; MAE: ANTIC sees the window (not used)
MEMAC_CPU        = %1000        ; MCE: CPU sees the window

; XDL control word bits (low byte, high byte)
XDLC_TMON        = $0001        ; text mode on
XDLC_GMON        = $0002        ; graphics mode on
XDLC_OVOFF       = $0004        ; overlay off
XDLC_MAPON       = $0008
XDLC_MAPOFF      = $0010
XDLC_RPTL        = $0020        ; + 1 byte: repeat count (lines - 1)
XDLC_OVADR       = $0040        ; + 3 bytes address, 2 bytes step
XDLC_OVSCRL      = $0080        ; + 2 bytes
XDLC_CHBASE      = $0100        ; + 1 byte: font address / 2048
XDLC_MAPADR      = $0200        ; + 5 bytes
XDLC_MAPPAR      = $0400        ; + 4 bytes
XDLC_OVATT       = $0800        ; + 2 bytes: width/palettes, priority
XDLC_HR          = $1000        ; 640-pixel 16-colour graphics (not for text)
XDLC_LR          = $2000
XDLC_END         = $8000        ; last XDL entry

; OVATT first byte
OVW_NARROW       = $00          ; 256 pixels
OVW_NORMAL       = $01          ; 320 pixels (640 in HR)
OVW_WIDE         = $02          ; 336 pixels
OV_PAL1          = $10          ; overlay uses palette 1
PF_PAL0          = $00          ; playfield uses palette 0

; Text mode is always 8-pixel characters on the hi-res pixel grid: 80 columns
; at normal overlay width. Do not set XDLC_HR on a text entry.
; Text mode cells are 2 bytes: character code, attribute.
; Attribute bits 6-0 = foreground colour index; bit 7 set = opaque
; background drawn in colour (attribute OR $80). VBXE Sheet always sets
; bit 7, and programs palette 1 entries n (foreground) and n+128 (background).
