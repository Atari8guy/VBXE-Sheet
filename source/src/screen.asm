; ---------------------------------------------------------------------------
; screen.asm - text output to the VBXE 80x24 screen, and the static layout
;
; All routines assume the screen bank (SCR_BANK) is mapped into the window.
; Characters are internal (screen) codes: store strings with dta d'...'.
; Strings end with $FF.
; ---------------------------------------------------------------------------

; scr_at: point PTR at row CUR_ROW, column CUR_COL
.proc scr_at
        ldx CUR_ROW
        lda CUR_COL
        asl @
        clc
        adc rowlo,x
        sta PTR
        lda rowhi,x
        adc #0
        sta PTR+1
        rts
.endp

; scr_fill_row: fill row X with character A in attribute CUR_ATTR
.proc scr_fill_row
        sta TMP
        stx CUR_ROW
        lda #0
        sta CUR_COL
        jsr scr_at
        ldy #0
lp      lda TMP
        sta (PTR),y
        iny
        lda CUR_ATTR
        sta (PTR),y
        iny
        cpy #SCR_PITCH
        bne lp
        rts
.endp

; scr_span: blank columns A .. X-1 of row CUR_ROW in attribute CUR_ATTR
.proc scr_span
        sta CUR_COL
        stx TMP+1
        jsr scr_at
        lda TMP+1
        sec
        sbc CUR_COL
        asl @
        sta TMP+1
        ldy #0
lp      lda #0
        sta (PTR),y
        iny
        lda CUR_ATTR
        sta (PTR),y
        iny
        cpy TMP+1
        bne lp
        rts
.endp

; scr_print: print the $FF-terminated string at (X lo, A hi) at CUR_ROW,
; CUR_COL in CUR_ATTR; advances CUR_COL
; scr_print: an internal-code string ending in $FF at X lo / A hi. A $FE in
; it draws the next character as a key letter (red, on the same background).
.proc scr_print
        stx SRC
        sta SRC+1
        lda #0
        sta lab
        jsr scr_at
lp      ldy #0
        lda (SRC),y
        cmp #$FF
        beq done
        ldx CUR_ATTR
        cmp #$FD                ; $FD: key names in white on red until the next
        bne nl
        lda lab
        eor #1
        sta lab
        inc SRC
        bne lp
        inc SRC+1
        bne lp
nl      ldy lab
        beq nl2
        ldx #ATTR_ERROR
        ldy #0
nl2     cmp #$FE
        bne pc
        inc SRC                 ; the key letter follows
        bne k1
        inc SRC+1
k1      lda (SRC),y
        ldx #ATTR_KEYSEL        ; red on the background in use
        ldy CUR_ATTR
        cpy #ATTR_MENUSEL
        beq k2
        ldx #ATTR_KEYBTN
        cpy #ATTR_HEAD
        beq k2
        ldx #ATTR_MENUKEY
k2      ldy #0
pc      sta (PTR),y
        iny
        txa
        sta (PTR),y
        inc CUR_COL
        inc SRC
        bne s1
        inc SRC+1
s1      lda PTR
        clc
        adc #2
        sta PTR
        bcc lp
        inc PTR+1
        bne lp
done    rts
lab     dta 0
.endp

; scr_char: put internal code A at CUR_ROW, CUR_COL in CUR_ATTR; advance
.proc scr_char
        pha
        jsr scr_at
        pla
        ldy #0
        sta (PTR),y
        iny
        lda CUR_ATTR
        sta (PTR),y
        inc CUR_COL
        rts
.endp

; scr_attr: set attribute A on X cells from CUR_ROW, CUR_COL (cursor bars)
.proc scr_attr
        sta TMP
        stx TMP+1               ; scr_at uses X
        jsr scr_at
        ldx TMP+1
        ldy #1
lp      lda TMP
        sta (PTR),y
        iny
        iny
        dex
        bne lp
        rts
.endp

; num_dec: convert NUM (16-bit) to internal-code digits in dbuf, length dlen
.proc num_dec
        ldx #0
        stx TMP+3               ; set once a non-zero digit is out
        ldy #0
pw      lda #0
        sta TMP+2
sub     lda NUM
        sec
        sbc p10lo,y
        sta TMP
        lda NUM+1
        sbc p10hi,y
        bcc nd
        sta NUM+1
        lda TMP
        sta NUM
        inc TMP+2
        bne sub
nd      lda TMP+2
        ora TMP+3
        beq skip
        lda TMP+2
        ora #$10                ; internal '0'
        sta dbuf,x
        sta TMP+3
        inx
skip    iny
        cpy #4
        bne pw
        lda NUM
        ora #$10
        sta dbuf,x
        inx
        stx dlen
        rts
p10lo   dta l(10000), l(1000), l(100), l(10)
p10hi   dta h(10000), h(1000), h(100), h(10)
.endp

; scr_numw: print NUM right-aligned in a field of X characters (X=0: no padding)
.proc scr_numw
        stx numw
        jsr num_dec
        lda numw
        sec
        sbc dlen
        bcc digits
        beq digits
        tax
pad     stx numw
        lda #0
        jsr scr_char
        ldx numw
        dex
        bne pad
digits  ldx #0
dl      stx numw
        lda dbuf,x
        jsr scr_char
        ldx numw
        inx
        cpx dlen
        bne dl
        rts
.endp

dbuf    dta 0,0,0,0,0
dlen    dta 0
numw    dta 0

; scr_hex2: print A as two hex digits
.proc scr_hex2
        pha
        lsr @
        lsr @
        lsr @
        lsr @
        jsr dig
        pla
        and #$0F
dig     tax
        lda hexdig,x
        jmp scr_char
.endp

hexdig  dta d'0123456789ABCDEF'

; ---------------------------------------------------------------------------
; draw_frame: menu bar and status line (the parts that do not scroll)
.proc draw_frame
        lda #SCR_BANK
        jsr vbxe_bank

        jsr draw_menubar
        jmp draw_status
.endp

; draw_status: status line, including free memory
.proc draw_status
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_STATUS
        sta CUR_ATTR
        ldx #ROW_STATUS
        lda #0
        jsr scr_fill_row
        lda #1
        sta CUR_COL
        ldx #<s_status          ; Ready  Recalc: Auto  Order: Cols
        lda #>s_status
        jsr scr_print
        ldx #<s_auto
        lda #>s_auto
        ldy auto_on
        bne st1
        ldx #<s_manual
        lda #>s_manual
st1     jsr scr_print
        ldx #<s_order
        lda #>s_order
        jsr scr_print
        ldx #<s_cols
        lda #>s_cols
        ldy by_rows
        beq st2
        ldx #<s_rows
        lda #>s_rows
st2     jsr scr_print
        lda #44
        sta CUR_COL
        ldx #<s_free
        lda #>s_free
        jsr scr_print
        lda free_k
        sta NUM
        lda free_k+1
        sta NUM+1
        ldx #0
        jsr scr_numw
        lda #$2B                ; internal 'K'
        jsr scr_char
        lda #58
        sta CUR_COL
        ldx #<s_core
        lda #>s_core
        jsr scr_print
        ldy #VB_MINOR_REV       ; detected core, e.g. "FX 1.26 at D640"
        lda (VB),y
        and #$0F
        ora #$10
        pha
        lda #$12                ; internal '2'
        jsr scr_char
        pla
        jsr scr_char
        ldx #<s_at
        lda #>s_at
        jsr scr_print
        lda VB+1
        jsr scr_hex2
        lda VB
        jmp scr_hex2
.endp

free_k  dta a(STORE_K)          ; free cell-store memory in K (milestone 3 keeps it current)

s_title   dta d'VBXE Sheet',$FF
s_status  dta d'Ready  Recalc: ',$FF
s_auto    dta d'Auto',$FF
s_manual  dta d'Manual',$FF
s_order   dta d'  Order: ',$FF
s_cols    dta d'Cols',$FF
s_rows    dta d'Rows',$FF
s_free    dta d'Free ',$FF
s_core    dta d'VBXE FX 1.',$FF
s_at      dta d' at ',$FF

; row address tables (CPU addresses inside the window)
rowlo   :SCR_ROWS+1 dta l(SCR_CPU + #*SCR_PITCH)    ; (row 24: off screen, for
rowhi   :SCR_ROWS+1 dta h(SCR_CPU + #*SCR_PITCH)    ;  Data > Save text)
