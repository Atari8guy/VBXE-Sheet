; ---------------------------------------------------------------------------
; help.asm - overlay OV_HELP (milestone 9 step 2): Help > Keys, the
; settings file, the mouse port, and Data > Save CSV (OV_DATA has no room).
;
; CSV, for modern spreadsheets: each row of the range a line, cells split by
; commas, lines ending CR LF. Numbers as the OS writes them (all ten digits:
; 12.5, 1E+10, 1.0E-03); a formula's value, not the formula; labels in
; double quotes ("" for a quote; control and cursor characters as spaces);
; an error cell #VALUE!; a blank cell nothing.
;
; Settings: Options > Save settings writes D:VBXESHT.CFG (D: is the drive
; and directory DOS uses by default, where the program was started); the
; program reads it when it starts. It holds key click, the printer codes,
; text overflow, automatic recalculation, by rows, headings and the last
; file name (so the file box opens where you last worked), and the mouse
; port.
; Layout: "VBXS", version 2, then those six bytes, the name's length, the
; name (40 bytes) and the mouse port (0 port 2, 1 port 1). Version 1 files
; (without the last byte) are still read: the mouse stays in port 2.
; ---------------------------------------------------------------------------

CFG_LEN = 4 + 1 + 6 + 1 + ILEN_MAX + 1

; x_cfgload: read the settings, if the file is there (quietly if not).
; A = the headings setting to use (1 on, 0 off)
.proc x_cfgload
        jsr cfg_name
        lda #4
        jsr dopen
        jmi no
        ldx #$10                ; GET CHARS: the whole record
        lda #<cbuf
        sta ICBAL,x
        lda #>cbuf
        sta ICBAH,x
        lda #CFG_LEN
        sta ICBLL,x
        lda #0
        sta ICBLH,x
        sta cbuf+CFG_LEN-1      ; (a version 1 file: mouse in port 2)
        lda #CIO_GETCHR
        jsr dcio
        sty rs
        jsr dclose
        lda rs
        bpl ok
        cmp #136                ; (end of file: a version 1 file is shorter)
        bne no
ok      ldx #3                  ; ours, and version 1 or 2?
c       lda cbuf,x
        cmp magic,x
        bne no
        dex
        bpl c
        lda cbuf+4
        beq no
        cmp #3
        bcs no
        lda cbuf+CFG_LEN-1
        and #1
        sta mouse_p1
        lda cbuf+5              ; (each 0 or 1)
        and #1
        sta click_on
        lda cbuf+6
        and #1
        sta prn_atari
        lda cbuf+7
        and #1
        sta text_ovf
        lda cbuf+8
        and #1
        sta auto_on
        lda cbuf+9
        and #1
        sta by_rows
        lda cbuf+11             ; the last file
        cmp #ILEN_MAX+1
        bcs h
        sta fn_len
        tax
n       dex
        bmi h
        lda cbuf+12,x
        sta fn_txt,x
        jmp n
h       jsr mport
        lda cbuf+10
        and #1
        rts
no      lda #1
        rts
rs      dta 0
.endp

; x_mport: Options > Mouse in port 1 (on / off)
.proc x_mport
        lda mouse_p1
        eor #1
        sta mouse_p1
.endp
; mport: read the mouse from port mouse_p1 (0: 2, 1: 1): the interrupt's
; four LSRs (the port 2 lines are PORTA's top half) or NOPs, and TRIG1 or
; TRIG0 for the button
.proc mport
        ldy #$4A                ; LSR
        lda #<(TRIG0+1)
        ldx mouse_p1
        beq p
        ldy #$EA                ; NOP
        lda #<TRIG0
p       sta mouse_poll.btn+1
        sei
        ldx #3
l       tya
        sta mouse_irq.sh,x
        dex
        bpl l
        cli
        rts
.endp

; x_cfgsave: Options > Save settings
.proc x_cfgsave
        ldx #4
m       lda magic,x
        sta cbuf,x
        dex
        bpl m
        lda click_on
        sta cbuf+5
        lda prn_atari
        sta cbuf+6
        lda text_ovf
        sta cbuf+7
        lda auto_on
        sta cbuf+8
        lda by_rows
        sta cbuf+9
        lda heads
        sta cbuf+10
        lda fn_len
        sta cbuf+11
        ldx #ILEN_MAX-1
n       lda fn_txt,x
        sta cbuf+12,x
        dex
        bpl n
        lda mouse_p1
        sta cbuf+CFG_LEN-1
        jsr cfg_name
        lda #8
        jsr dopen
        bmi err
        ldx #0
w       stx i
        lda cbuf,x
        jsr wbyte
        ldx i
        inx
        cpx #CFG_LEN
        bne w
        jsr dclose
        bmi err
        ldx #<s_csaved
        lda #>s_csaved
        jmp with_name
err     ldx #<s_cerr
        lda #>s_cerr
; errmsg: the message at X lo / A hi, then disk error Y's number, on the
; status line
errmsg  stx em+1
        sta em+2
        sty NUM                 ; (a disk error: its number)
        lda #0
        sta NUM+1
        jsr num_dec
        ldx #0
e1
em      lda s_cerr,x            ; (the address is set above)
        cmp #$FF
        beq e2
        sta hbuf,x
        inx
        bne e1
e2      ldy #0
e3      lda dbuf,y
        sta hbuf,x
        inx
        iny
        cpy dlen
        bne e3
        lda #$FF
        sta hbuf,x
        ldx #<hbuf
        lda #>hbuf
        jmp status_msg
i       dta 0
.endp
hbuf    .ds 32

; x_cask: Save CSV's range (the selection, or the cursor's cell, offered).
; C set = cancelled. (ask_rng4 puts it in yc1..yr2: OV_DATA's addresses,
; free space in this overlay)
.proc x_cask
        jsr sel_txt4
        lda #<s_crng
        ldx #>s_crng
        jsr ask_rng4
        bcs x
        lda yc1
        sta dc1
        lda yc2
        sta dc2
        lda yr1
        sta dr1
        lda yr2
        sta dr2
        clc
x       rts
.endp

; x_csv: write the range to fname as CSV
.proc x_csv
        lda #8
        jsr dopen
        bmi err
        lda dr1
        sta r
rl      lda dc1
        sta c
cl      lda c
        cmp dc1
        beq c1
        lda #','
        jsr wbyte
c1      lda c
        sta st_c
        lda r
        sta st_r
        jsr ccell
        lda c
        cmp dc2
        beq eol
        inc c
        bne cl
eol     lda #13                 ; CR LF
        jsr wbyte
        lda #10
        jsr wbyte
        lda r
        cmp dr2
        beq end
        inc r
        bne rl
end     jsr dclose
        bmi err
        ldx #<s_csav
        lda #>s_csav
        jmp with_name
err     ldx #<s_cder
        lda #>s_cder
        jmp x_cfgsave.errmsg
c       dta 0
r       dta 0
.endp

; ccell: the cell at (st_c, st_r) as a CSV field
.proc ccell
        jsr cell_get
        bcc g
x0      rts                     ; blank: nothing
g       lda cellbuf
        and #$C0
        cmp #$40
        beq lab
        cmp #$80
        bne x0
        lda cellbuf+2
        and #$20
        bne er
        ldx #5                  ; a number: the OS's text for it
v       lda cellbuf+4,x
        sta FR0,x
        dex
        bpl v
        jsr FASC
        ldy #0
f       lda (INBUFF),y
        sta ch
        and #$7F
        jsr wbyte
        lda ch
        bmi x0
        iny
        bne f
er      ldx #0                  ; #VALUE!
e1      lda s_cerv,x
        beq x
        stx t
        jsr wbyte
        ldx t
        inx
        bne e1
lab     lda #'"'
        jsr wbyte
        lda cellbuf+3
        and #$7F
        sta n
        ldx #0
l       cpx n
        beq le
        stx t
        lda cellbuf+REC_HDR,x
        and #$7F
        cmp #' '                ; control and cursor characters: a space
        bcc sp
        cmp #$7D
        bcc ok
sp      lda #' '
ok      sta ch
        cmp #'"'                ; a quote is written twice
        bne w
        jsr wbyte
w       lda ch
        jsr wbyte
        ldx t
        inx
        bne l
le      lda #'"'
        jmp wbyte
x       rts
n       dta 0
t       dta 0
ch      dta 0
.endp

; cfg_name: fname = D:VBXESHT.CFG
.proc cfg_name
        ldx #s_cfgn_e-s_cfgn-1
c       lda s_cfgn,x
        sta fname,x
        dex
        bpl c
        rts
.endp

magic   dta c'VBXS', 2
s_cfgn  dta c'D:VBXESHT.CFG', $9B
s_cfgn_e
s_csaved dta d'Settings saved in ',$FF
s_cerr  dta d'Settings not saved: disk error ',$FF
s_cder  dta d'CSV not saved: disk error ',$FF
s_crng  dta d'Save which cells as CSV? (A1:D10)',$FF
s_csav  dta d'Saved CSV as ',$FF
s_cerv  dta c'#VALUE!',0
cbuf    .ds CFG_LEN

; ===========================================================================
; x_keys: Help > Keys - a page of the keys, until a key or a click
.proc x_keys
        jsr ptr_hide
        lda #SCR_BANK
        jsr vbxe_bank
        lda #3
        sta rx
        lda #1
        sta ry
        lda #74
        sta rw
        lda #22
        sta rh
        lda #ATTR_MENU
        sta CUR_ATTR
        jsr box
        lda #<lines             ; the lines, one per row from row 2
        sta lp
        lda #>lines
        sta lp+1
        lda #2
        sta CUR_ROW
l       ldy #0
        lda (lp),y
        cmp #$FE                ; (end of the page)
        beq w
        lda #5
        sta CUR_COL
        ldx lp
        lda lp+1
        jsr scr_print
        ldy #0                  ; to the next line
f       lda (lp),y
        iny
        cmp #$FF
        bne f
        tya
        clc
        adc lp
        sta lp
        bcc i
        inc lp+1
i       inc CUR_ROW
        bne l
w       jsr ptr_show
wl      jsr mouse_poll          ; until a key or a click
        lda m_moved
        beq wb
        jsr ptr_hide
        jsr ptr_show
wb      lda m_down
        bne done
        lda CH
        cmp #$FF
        beq wl
        lda #$FF
        sta CH
done    jsr ptr_hide
        inc wchg
        jsr view_draw
        jmp ptr_show
.endp
lp      = TMP

lines
 dta d'                          ',$FD,d' Keys ',$FD,$FF
 dta $FD,d' Ctrl+arrows ',$FD,d'  Move the cursor (with Shift: a screen at a time)',$FF
 dta $FD,d' Tab ',$FD,d' ',$FD,d' Shift+Tab ',$FD,d'  Right / left one cell',$FF
 dta $FD,d' Shift+Clear ',$FD,d'  Home (A1)',$FF
 dta $FD,d' Return ',$FD,d'  Edit this cell     ',$FD,d' Shift+Delete ',$FD,d'  Erase this cell',$FF
 dta $FD,d' Ctrl+, ',$FD,d' ',$FD,d' Ctrl+. ',$FD,d'  Narrow / widen this column',$FF
 dta $FD,d' / ',$FD,d'  SynCalc commands: /FP2 A1:D10, /LSW D:FILE, /PW A1:H20',$FF
 dta $FD,d' OPTION ',$FD,d'  Menus (or click the bar)   ',$FD,d' START ',$FD,d'  Recalculate',$FF
 dta $FD,d' SELECT ',$FD,d'  The other window pane      ',$FD,d' Ctrl+K ',$FD,d'  Key click',$FF
 dta $FD,d' Esc ',$FD,d'  Quit (it asks first)',$FF
 dta $FF
 dta d'Typing: a digit . + - @ ( or [ starts a number or formula,',$FF
 dta d'anything else a label. While typing:',$FF
 dta $FD,d' Ctrl+left/right ',$FD,d' move  ',$FD,d' Backspace ',$FD,d' ',$FD,d' Ctrl+Delete ',$FD,d' delete',$FF
 dta $FD,d' Shift+Clear ',$FD,d' clear  ',$FD,d' Return ',$FD,d' enter  ',$FD,d' Esc ',$FD,d' cancel',$FF
 dta d'Printer codes: ',$FD,d' Shift+Esc ',$FD,d' Escape  ',$FD,d' Ctrl+letter ',$FD,d' its code',$FF
 dta $FF
 dta d'Mouse: click a cell to go there, drag to select, click the entry',$FF
 dta d'line to place the cursor in it, click a pane to switch to it.',$FF
 dta d'                 Press any key, or click, to close',$FF
 dta $FE
