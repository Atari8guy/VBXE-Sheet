; ---------------------------------------------------------------------------
; dlgres.asm - dialogs and the CIO call used by overlay OV_DATA (dif.asm),
; kept in the main program for room. Their data (k_tab4, yc1..yr2) is in the
; overlay, which is always loaded when they run.
; ---------------------------------------------------------------------------

sel_txt4
        lda #0
        sta ilen
        lda sel_on
        bne d_s3
        lda cur_c
        ldx cur_r
        jmp cell_put4
d_s3      jsr sel_bounds
        lda c1
        ldx r1
        jsr cell_put4
        lda #':'
        jsr ib4
        lda c2
        ldx r2
        jmp cell_put4

; cell_put4: column A, row X added to ibuf as text
.proc cell_put4
        stx r
        jsr colname
        ldx #0
c       lda cn_buf,x
        clc
        adc #$20
        jsr ib4
        inx
        cpx cn_len
        bne c
        lda r
        clc
        adc #1
        sta NUM
        lda #0
        adc #0
        sta NUM+1
        jsr num_dec
        ldx #0
d       lda dbuf,x
        clc
        adc #$20
        jsr ib4
        inx
        cpx dlen
        bne d
        rts
r       dta 0
.endp

.proc ib4                       ; (keeps X)
        ldy ilen
        cpy #ILEN_MAX
        bcs x
        sta ibuf,y
        inc ilen
x       rts
.endp

; ask_rng4: prompt A lo / X hi -> yc1..zc2, yr1..zr2. C set = Esc or bad
.proc ask_rng4
        sta ask_p
        stx ask_p+1
        jsr ask
        jcs x
        ldx #0
s       cpx ilen
        beq one
        lda ibuf,x
        cmp #':'
        beq two
        inx
        bne s
one     jsr parse_cell
        bcs bad
        lda rd_col
        sta yc1
        sta yc2
        lda rd_row
        sta yr1
        sta yr2
        clc
        rts
two     stx k
        lda ilen
        sta full
        stx ilen
        jsr parse_cell
        bcs bad
        lda rd_col
        sta yc1
        lda rd_row
        sta yr1
        ldx k
        ldy #0
mv      inx
        cpx full
        bcs mvd
        lda ibuf,x
        sta ibuf,y
        iny
        bne mv
mvd     sty ilen
        jsr parse_cell
        bcs bad
        lda rd_col
        cmp yc1
        bcs c2
        ldx yc1
        stx yc2
        sta yc1
        jmp r
c2      sta yc2
r       lda rd_row
        cmp yr1
        bcs r2
        ldx yr1
        stx yr2
        sta yr1
        clc
        rts
r2      sta yr2
        clc
        rts
bad     ldx #<s_badcell
        lda #>s_badcell
        jsr status_msg
        sec
x       rts
k       dta 0
full    dta 0
.endp

; pick4: a box with the line at A lo / X hi; one of the keys at k_tab4+Y
; -> A (ATASCII, capitals). C set = Esc
.proc pick4
        sta ask_p
        stx ask_p+1
        sty kp
        lda #12
        sta rx
        lda #9
        sta ry
        lda #56
        sta rw
        lda #4
        sta rh
        jsr rect_save
        lda #ATTR_MENU
        sta CUR_ATTR
        jsr box
        lda #10
        sta CUR_ROW
        lda #14
        sta CUR_COL
        ldx ask_p
        lda ask_p+1
        jsr scr_print
lp      jsr getkey
        cmp #$1C
        beq esc
        jsr key_ascii
        bcs lp
        jsr upper
        sta k
        ldx kp
kk      lda k_tab4,x
        beq lp
        cmp k
        beq got
        inx
        bne kk
got     jsr rect_restore
        lda k
        clc
        rts
esc     jsr rect_restore
        sec
        rts
k       dta 0
kp      dta 0
.endp

; dcio: CIO command A on channel 1, interrupts and the window off meanwhile
.proc dcio
        ldx #$10
        sta ICCOM,x
        jsr io_off
        ldx #$10
        jsr CIOV
        sty st
        jsr io_on
        ldy st
        rts
st      dta 0
.endp


; --- file output for OV_DATA (dif.asm): open, buffered writing, close ---

; dopen: open fname, A = 4 read / 8 write. N set = error (status in Y)
.proc dopen
        pha
        lda #0
        sta wp
        lda #CIO_CLOSE
        jsr dcio
        ldx #$10
        lda #<fname
        sta ICBAL,x
        lda #>fname
        sta ICBAH,x
        pla
        sta ICAX1,x
        sta d_mode
        lda #0
        sta ICAX2,x
        lda #CIO_OPEN
        jmp dcio
.endp
d_mode    dta 0

; dclose: write what is left, close. N set = an error on the way
.proc dclose
        lda #1
        sta st
        lda d_mode
        cmp #8
        bne c
        lda wp
        beq c
        jsr flush
        bpl c
        sty st
c       lda #CIO_CLOSE
        jsr dcio
        ldy st
        cpy #1
        bne e
        rts                     ; (N clear)
e       lda #$80                ; (N set, Y the status)
        rts
st      dta 0
.endp

; wstr: the string at X lo / Y hi (0 at its end; $9B in it for EOL)
.proc wstr
        stx SRC
        sty SRC+1
        ldy #0
l       lda (SRC),y
        beq x
        sty t
        jsr wbyte
        ldy t
        iny
        bne l
x       rts
t       dta 0
.endp

; wnum: A as decimal digits
.proc wnum
        sta NUM
        lda #0
        sta NUM+1
        jsr num_dec
        ldx #0
l       stx t
        lda dbuf,x
        clc
        adc #$20
        jsr wbyte
        ldx t
        inx
        cpx dlen
        bne l
        lda #$9B
        jmp wbyte
t       dta 0
.endp

; wbyte: A to the file (keeps X and Y)
.proc wbyte
        stx sx
        ldx wp
        sta IOB,x
        inc wp
        bne x
        sty sy
        jsr flush               ; (a full 256)
        ldy sy
x       ldx sx
        rts
sx      dta 0
sy      dta 0
.endp
wp      dta 0

; flush: wp bytes (0 = 256) from IOB
.proc flush
        ldx #$10
        lda #<IOB
        sta ICBAL,x
        lda #>IOB
        sta ICBAH,x
        lda wp
        sta ICBLL,x
        lda #0
        sta wp
        sta ICBLH,x
        lda ICBLL,x
        bne p
        inc ICBLH,x
p       lda #CIO_PUTCHR
        jmp dcio
.endp

