; ---------------------------------------------------------------------------
; speed.asm - Help > Speed test (milestone 5): fills an empty sheet with
; 200 rows of a number and nine formulas (1,800 formulas), then times one
; recalculation with the system clock.
; ---------------------------------------------------------------------------
SPD_ROWS = 200

.proc x_speed
        lda used_c
        beq go
        ldx #<s_spneed
        lda #>s_spneed
        jmp status_msg
go      lda #0
        sta sp_r
row     lda #0                  ; column A: the row number
        sta st_c
        lda sp_r
        sta st_r
        clc
        adc #1
        sta FR0
        lda #0
        sta FR0+1
        jsr IFP
        jsr sp_head
        ldx #5
v       lda FR0,x
        sta cellbuf+4,x
        sta cellbuf+REC_HDR+1,x
        dex
        bpl v
        lda #TK_NUM
        sta cellbuf+REC_HDR
        lda #7
        sta cellbuf+3
        jsr cell_put
        bcs full
        lda #0                  ; columns B-J: the formulas
        sta sp_t
        lda #1
        sta sp_c
col     lda sp_c
        sta st_c
        lda sp_r
        sta st_r
        jsr sp_head
        ldx sp_t
        lda spd_tab,x
        sta cellbuf+3
        sta n
        inx
        ldy #0
cp      lda spd_tab,x
        sta cellbuf+REC_HDR,y
        inx
        iny
        cpy n
        bne cp
        stx sp_t
        jsr cell_put
        bcs full
        inc sp_c
        lda sp_c
        cmp #SPD_COLS+1
        bne col
        inc sp_r
        lda sp_r
        cmp #SPD_ROWS
        jne row

        jsr frame               ; time one recalc
        lda RTCLOK+2
        sta t0
        lda RTCLOK+1
        sta t0+1
        jsr recalc
        lda RTCLOK+2
        sec
        sbc t0
        sta jf
        lda RTCLOK+1
        sbc t0+1
        sta jf+1
        jsr view_draw
        jsr draw_status
        jmp sp_report
full    jsr view_draw
        jsr draw_status
        ldx #<s_full
        lda #>s_full
        jmp status_msg
n       dta 0
.endp

; frame: wait for the clock to tick, so timing starts on a frame edge
.proc frame
        lda RTCLOK+2
w       cmp RTCLOK+2
        beq w
        rts
.endp

; sp_head: record header for a number cell, value 0
.proc sp_head
        lda gfmt
        and #$3C
        ora #$80
        sta cellbuf
        jsr fmt_rest
        ldx #5
        lda #0
z       sta cellbuf+4,x
        dex
        bpl z
        rts
.endp

; sp_report: "1800 formulas: nnnnn frames = nn.n s" on the status line
.proc sp_report
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_STATUS
        sta CUR_ATTR
        lda #ROW_STATUS
        sta CUR_ROW
        lda #1
        sta CUR_COL
        ldx #42
c       stx t
        lda #0
        jsr scr_char
        ldx t
        dex
        bne c
        lda #1
        sta CUR_COL
        ldx #<s_sp1
        lda #>s_sp1
        jsr scr_print
        lda jf
        sta NUM
        lda jf+1
        sta NUM+1
        ldx #0
        jsr scr_numw
        ldx #<s_sp2
        lda #>s_sp2
        jsr scr_print
        lda #6                  ; tenths of a second: frames / 6 (NTSC), / 5 (PAL)
        sta dv
        lda PAL
        and #$0E
        bne nt
        lda #5
        sta dv
nt      lda jf
        sta q
        lda jf+1
        sta q+1
        lda #0
        sta rm
        ldx #16                 ; q = q / dv
d       asl q
        rol q+1
        rol rm
        lda rm
        cmp dv
        bcc d2
        sbc dv
        sta rm
        inc q
d2      dex
        bne d
        lda q                   ; whole seconds = q / 10, tenths = q mod 10
        sta NUM
        lda q+1
        sta NUM+1
        lda #0
        sta rm
        ldx #16
e       asl NUM
        rol NUM+1
        rol rm
        lda rm
        cmp #10
        bcc e2
        sbc #10
        sta rm
        inc NUM
e2      dex
        bne e
        ldx #0
        jsr scr_numw
        lda #$0E                ; internal '.'
        jsr scr_char
        lda rm
        ora #$10
        jsr scr_char
        ldx #<s_sp3
        lda #>s_sp3
        jsr scr_print
        lda #1
        sta msg_on
        rts
t       dta 0
dv      dta 0
q       dta a(0)
rm      dta 0
.endp

PAL     = $D014
sp_r    dta 0
sp_c    dta 0
sp_t    dta 0
t0      dta a(0)
jf      dta a(0)
s_spneed dta d'Speed test needs an empty sheet',$FF
s_sp1   dta d'Speed test: ',$FF
s_sp2   dta d' frames = ',$FF
s_sp3   dta d' s',$FF

        icl 'speeddata.asm'
