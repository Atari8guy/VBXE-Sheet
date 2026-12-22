; ---------------------------------------------------------------------------
; vbxe.asm - VBXE detection, MEMAC, palette, XDL setup and shutdown
; ---------------------------------------------------------------------------

; vbxe_detect: find an FX 1.2x core at $D640 or $D740.
; out: C clear = found (VB points at base+$40), C set = not found
.proc vbxe_detect
        lda #$40
        sta VB
        lda #$D6
        sta VB+1
        jsr vbxe_check
        bcc found
        lda #$D7
        sta VB+1
        jsr vbxe_check
found  rts

.endp

.proc vbxe_check
        ldy #VB_CORE_VERSION
        lda (VB),y
        cmp #$10                ; FX core
        bne no
        ldy #VB_MINOR_REV
        lda (VB),y
        and #$70
        cmp #$20                ; 1.2x
        bne no
        clc
        rts
no     sec
        rts

; vbxe_bank: map VRAM bank A (4K units) into the window at WIN
.endp

.proc vbxe_bank
        sta cur_bank            ; (io_on maps it again after a disk call)
        ora #$80                ; MEMAC A global enable
        ldy #VB_MEMAC_BANK
        sta (VB),y
        rts

; vbxe_init: switch the window on, load font, XDL and palette (display stays off)
.endp

.proc vbxe_init
        ldy #VB_VIDEO_CONTROL
        lda #0
        sta (VB),y              ; XDL off while we build it
        ldy #VB_MEMAC_CTRL
        lda #(>WIN & $F0) | MEMAC_CPU | MEMAC_4K ; window at $8000, 4K, CPU access
        sta (VB),y
        lda #OV_INIT            ; (the set-up code is an overlay)
        jsr ov_load
        jsr font_load
        jsr xdl_load
        jmp palette_load
.endp

; vbxe_show: point VBXE at the XDL and switch the overlay on
.proc vbxe_show
        ldy #VB_XDL_ADR0
        lda #<XDL_VRAM
        sta (VB),y
        iny
        lda #>XDL_VRAM
        sta (VB),y
        iny
        lda #^XDL_VRAM
        sta (VB),y
        ldy #VB_VIDEO_CONTROL
        lda #VC_XDL_ENABLE
        sta (VB),y
        rts

; vbxe_off: display off, window off (before returning to DOS)
.endp

.proc vbxe_off
        ldy #VB_VIDEO_CONTROL
        lda #0
        sta (VB),y
        ldy #VB_MEMAC_BANK
        sta (VB),y
        ldy #VB_MEMAC_CTRL
        sta (VB),y
        rts

.endp
; ---------------------------------------------------------------------------
; Colours (the palette itself is in init.asm). Attribute A uses palette-1 entry A&$7F as foreground and A as
; background. Change the look of the whole program here.
ATTR_CELL    = $81      ; sheet cells
ATTR_HEAD    = $82      ; row and column headings
ATTR_MENU    = $83      ; menu bar
ATTR_CURSOR  = $84      ; cell cursor
ATTR_ENTRY   = $85      ; entry line
ATTR_STATUS  = $86      ; status line
ATTR_MENUKEY = $87      ; highlighted letter in menu titles
ATTR_ERROR   = $88      ; error messages on the status line
; ($89: no longer used)
ATTR_MENUDIM = $8A      ; menu items not available yet
ATTR_MENUSEL = $8B      ; highlighted menu item / open menu title
ATTR_RANGE   = $8C      ; selected range
ATTR_KEYSEL  = $8D      ; key letter on a highlighted button
ATTR_KEYBTN  = $8E      ; key letter on a plain button
ATTR_ENTRYL  = $8F      ; entry line while typing a label
ATTR_ENTRYV  = $90      ; entry line while typing a number or formula (point mode)
ATTR_ENTRYE  = $A1      ; entry line while editing a number or formula (edit mode)

cur_bank dta 0                 ; the VRAM bank in the window
