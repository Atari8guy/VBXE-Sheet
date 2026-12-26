; ---------------------------------------------------------------------------
; init.asm - overlay OV_INIT: the VBXE set-up run once at the start (font,
; XDL, palette), moved out of the main program to make room (milestone 10)
; ---------------------------------------------------------------------------

; the message when there is no VBXE: without VBXE the overlays are not
; stored, and this one, loaded last at OVL, is still there to print from
msg_novbxe
        dta $9B, c'VBXE Sheet needs a VBXE card', $9B
        dta c'(FX core 1.2x at $D640 or $D740).', $9B
        dta c'None was found. Press any key.', $9B
msg_novbxe_end

; font_load: OS font -> VRAM chars 0-127, inverse copy -> chars 128-255

.proc font_load
        lda #FONT_BANK
        jsr vbxe_bank
        lda #<ROMFONT
        sta SRC
        lda #>ROMFONT
        sta SRC+1
        lda #<FONT_CPU
        sta PTR
        lda #>FONT_CPU
        sta PTR+1
        lda #<(FONT_CPU+$400)   ; inverse copy goes 1K higher
        sta TMP
        lda #>(FONT_CPU+$400)
        sta TMP+1
        ldx #4                  ; 4 pages = 128 chars
pg      ldy #0
lp      lda (SRC),y
        sta (PTR),y
        eor #$FF
        sta (TMP),y
        iny
        bne lp
        inc SRC+1
        inc PTR+1
        inc TMP+1
        dex
        bne pg
        rts

; xdl_load: copy the XDL into VRAM
.endp

.proc xdl_load
        lda #XDL_BANK
        jsr vbxe_bank
        ldy #xdl_len-1
lp     lda xdl,y
        sta XDL_CPU,y
        dey
        bpl lp
        ldy #dl_len-1           ; and ANTIC's display list, at ANTIC_DL
dl      lda dl_data,y
        sta ANTIC_DL,y
        dey
        bpl dl
        rts

; palette_load: program palette 1 from pal_table (index, r, g, b; $FF ends)
.endp

.proc palette_load
        ldy #VB_PSEL
        lda #1
        sta (VB),y
        ldx #0
lp     lda pal_table,x
        cmp #$FF
        beq done
        ldy #VB_CSEL
        sta (VB),y
        ldy #VB_CR
        lda pal_table+1,x
        sta (VB),y
        iny
        lda pal_table+2,x
        sta (VB),y
        iny
        lda pal_table+3,x
        sta (VB),y
        txa
        clc
        adc #4
        tax
        bne lp
done   rts

.endp
; ---------------------------------------------------------------------------
; XDL: 24 blank lines (matches the normal ANTIC top border), then
; 192 lines (24 rows x 8) of 80-column text from SCR_VRAM, then the overlay
; off for the rest of the frame. (Ending the XDL on the text entry left text
; mode on below the status line and in the top overscan, showing the VRAM
; after the screen: the scratch row 24 and the file box's work, as garbage.)
XDL_TEXT = XDLC_TMON | XDLC_RPTL | XDLC_OVADR | XDLC_CHBASE | XDLC_OVATT
xdl
        dta a(XDLC_OVOFF | XDLC_RPTL), 23
        dta a(XDL_TEXT), SCR_ROWS*8-1
        dta l(SCR_VRAM), h(SCR_VRAM), ^SCR_VRAM, a(SCR_PITCH)  ; OVADR + step
        dta FONT_VRAM / $800                                   ; CHBASE
        dta OVW_NORMAL | OV_PAL1 | PF_PAL0, $FF                ; OVATT
        dta a(XDLC_OVOFF | XDLC_END)                           ; then nothing
xdl_len = * - xdl

; ANTIC's display list: blank lines only, at ANTIC_DL ($9C00, outside
; $4000-$7FFF: SpartaDOS X and RAM disks switch extended memory banks in
; there during disk access, and ANTIC, if it sees the bank, read a different
; display list and showed garbage above and below the VBXE screen)
dl_data
        :3 dta $70              ; (JVB waits for the next frame: the rest stays blank)
        dta $41, a(ANTIC_DL)
dl_len = * - dl_data

pal_table                       ; (at most 256 bytes: palette_load counts in X)
        dta $01, 200,200,200,  $81,  32, 34, 44     ; cell: light grey on charcoal
        dta $02,   0,  0,  0,  $82, 150,152,164     ; heading: black on grey
        dta $03,   0,  0,  0,  $83, 120,160,224     ; menu: black on light blue
        dta $04,   0,  0,  0,  $84, 232,208, 88     ; cursor: black on amber
        dta $05, 255,255,255,  $85,  40, 64,128     ; entry: white on blue
        dta $06, 220,220,230,  $86,  24, 32, 80     ; status: off-white on navy
        dta $07, 128, 16, 16,  $87, 120,160,224     ; menu key: dark red on light blue
        dta $08, 255,255,255,  $88, 176, 24, 24     ; error: white on red
        dta $0A,  80, 96,140,  $8A, 120,160,224     ; dimmed: grey-blue on light blue
        dta $0B, 255,255,255,  $8B,  40, 64,128     ; menu selection: white on blue
        dta $0C,  20, 40, 20,  $8C, 150,200,150     ; range: dark green on light green
        dta $0D, 255,120,120,  $8D,  40, 64,128     ; key letter: light red on blue
        dta $0E, 128, 16, 16,  $8E, 150,152,164     ; key letter: dark red on grey
        dta $0F,   0,  0,  0,  $8F, 180,214,250     ; typing a label: black on light blue
        dta $10,   0,  0,  0,  $90, 150,220,150     ; typing a number or formula: black on light green
; pointer arrow colours: attribute A + $10 = arrow on A's own background
        dta $11, 255,220, 60,  $91,  32, 34, 44     ; on cells: yellow
        dta $12,   0,  0,  0,  $92, 150,152,164     ; on headings: black
        dta $13,   0,  0,  0,  $93, 120,160,224     ; on the menu bar
        dta $14,   0,  0,  0,  $94, 232,208, 88     ; on the cursor
        dta $15, 255,220, 60,  $95,  40, 64,128     ; on the entry line
        dta $16, 255,220, 60,  $96,  24, 32, 80     ; on the status line
        dta $17,   0,  0,  0,  $97, 120,160,224     ; on a menu hotkey
        dta $18, 255,220, 60,  $98, 176, 24, 24     ; on an error message
        dta $1A,   0,  0,  0,  $9A, 120,160,224     ; on a dimmed item
        dta $1B, 255,220, 60,  $9B,  40, 64,128     ; on a highlighted item
        dta $1C,   0,  0,  0,  $9C, 150,200,150     ; on a selected range
        dta $1D, 255,220, 60,  $9D,  40, 64,128     ; on a key letter (button)
        dta $1E,   0,  0,  0,  $9E, 150,152,164
        dta $1F,   0,  0,  0,  $9F, 180,214,250     ; on the entry line, typing a label
        dta $20,   0,  0,  0,  $A0, 150,220,150     ; on the entry line, typing a value
        dta $21,   0,  0,  0,  $A1, 140,214,206     ; editing a number or formula: black on teal
        dta $31,   0,  0,  0,  $B1, 140,214,206     ; (the pointer on it)
        dta $FF

