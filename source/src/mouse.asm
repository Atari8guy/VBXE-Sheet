; ---------------------------------------------------------------------------
; mouse.asm - Atari ST mouse in joystick port 2 (or 1), and the pointer
;
; The ST mouse sends raw quadrature signals. In port 2: X on PORTA bits 4-5,
; Y on bits 6-7, left button on TRIG1 (port 1: bits 0-3 and TRIG0).
; Port 2 unless Options > Mouse in port 1 is on (mouse_p1, kept in the
; settings file): mport (help.asm) then turns the interrupt's four LSRs into
; NOPs and points the button read at TRIG0.
; POKEY timer 2 interrupts about 1,000 times a
; second; the handler decodes the changes into signed counts (mdx, mdy).
; mouse_poll, called from the main loop, turns counts into a character-cell
; position (mx 0-79, my 0-23) and reports button presses and releases.
; ---------------------------------------------------------------------------

PORTA   = $D300
TRIG0   = $D010
AUDF2   = $D202
AUDC2   = $D203
AUDCTL  = $D208
STIMER  = $D209
IRQEN   = $D20E
POKMSK  = $10
VTIMR2  = $0212

MOUSE_XDIV  = 4                 ; mouse counts per character, across
MOUSE_YDIV  = 6                 ; and down: raise for a slower pointer
MOUSE_INVX  = 1                 ; 1 = reverse (set for Brett's ST mouse)
MOUSE_INVY  = 1

; mlines: the mouse's four lines in bits 0-3 of A (port 2: at the start;
; the interrupt has its own, which mport changes for port 1)
.macro mlines
        lda PORTA
        lsr @
        lsr @
        lsr @
        lsr @
.endm

; mouse_on: start sampling
.proc mouse_on
        lda VTIMR2
        sta old_vtimr2
        lda VTIMR2+1
        sta old_vtimr2+1
        sei
        lda #<mouse_irq
        sta VTIMR2
        lda #>mouse_irq
        sta VTIMR2+1
        mlines                  ; start from the current line state
        and #$03
        asl @
        asl @
        sta mox
        mlines
        and #$0C
        sta moy
        lda #0
        sta mdx
        sta mdy
        sta AUDC2               ; channel 2 silent: it only times the samples
        lda #1
        sta AUDCTL              ; 15 kHz base clock
        lda #15
        sta AUDF2               ; / 16 = about 980 samples a second
        lda POKMSK
        ora #$02                ; timer 2 interrupt on
        sta POKMSK
        sta IRQEN
        sta STIMER
        cli
        lda #40
        sta mx
        lda #12
        sta my
        rts
.endp

; mouse_off: stop sampling, put the vector back (before returning to DOS)
.proc mouse_off
        sei
        lda POKMSK
        and #$FD
        sta POKMSK
        sta IRQEN
        lda old_vtimr2
        sta VTIMR2
        lda old_vtimr2+1
        sta VTIMR2+1
        lda #0
        sta AUDCTL
        cli
        rts
.endp

; io_off / io_on: around every disk (CIO) call. The mouse interrupt is
; switched off: SpartaDOS X can swap its own code into $4000-$7FFF during a
; call, and a mouse interrupt then would run whatever is there instead of
; mouse_irq; disk transfers also change AUDCTL, which the timer depends on.
; The window into VBXE memory is closed too, in case DOS uses $8000-$8FFF.
.proc io_off
        sei
        lda POKMSK
        and #$FD
        sta POKMSK
        sta IRQEN
        cli
        ldy #VB_MEMAC_CTRL
        lda #0
        sta (VB),y
        rts
.endp
.proc io_on
        ldy #VB_MEMAC_CTRL      ; the window back, on the same bank
        lda #(>WIN & $F0) | MEMAC_CPU | MEMAC_4K
        sta (VB),y
        lda cur_bank
        jsr vbxe_bank
        sei
        lda #0
        sta AUDC2
        lda #1
        sta AUDCTL
        lda #15
        sta AUDF2
        lda POKMSK
        ora #$02
        sta POKMSK
        sta IRQEN
        sta STIMER
        cli
        rts
.endp

; mouse_irq: timer 2 interrupt (the OS has pushed A)
.proc mouse_irq
        cld                     ; (an interrupt can come in decimal mode)
        txa
        pha
        lda PORTA
sh      lsr @                   ; (NOPs for port 1: mport)
        lsr @
        lsr @
        lsr @
        sta t
        and #$03                ; X: previous state << 2 | new state
        ora mox
        tax
        lda qtab_x,x
        clc
        adc mdx
        sta mdx
        lda t
        and #$03
        asl @
        asl @
        sta mox
        lda t                   ; Y: same, from bits 2-3
        lsr @
        lsr @
        and #$03
        ora moy
        tax
        lda qtab_y,x
        clc
        adc mdy
        sta mdy
        lda t
        and #$0C
        sta moy
        pla
        tax
        pla
        rti
t       dta 0
.endp

; quadrature step for (previous << 2 | new): +1, -1 or 0
qtab_p  dta 0, 1, $FF, 0,  $FF, 0, 0, 1,  1, 0, 0, $FF,  0, $FF, 1, 0
qtab_n  dta 0, $FF, 1, 0,  1, 0, 0, $FF,  $FF, 0, 0, 1,  0, 1, $FF, 0
.if MOUSE_INVX
qtab_x  = qtab_n
.else
qtab_x  = qtab_p
.endif
.if MOUSE_INVY
qtab_y  = qtab_n
.else
qtab_y  = qtab_p
.endif

; mouse_poll: update mx, my; m_moved = 1 if the cell changed;
; m_down / m_up = 1 on a button press / release; m_btn = button held
.proc mouse_poll
        lda #0
        sta m_moved
        sta m_down
        sta m_up
        sei
        lda mdx
        sta dx
        lda mdy
        sta dy
        lda #0
        sta mdx
        sta mdy
        cli
        lda dx
        clc
        adc subx
        sta subx
xl      lda subx
        bmi xn
        cmp #MOUSE_XDIV
        bcc xd
        sbc #MOUSE_XDIV
        sta subx
        lda mx
        cmp #SCR_COLS-1
        bcs xl
        inc mx
        inc m_moved
        bne xl
xn      cmp #256-MOUSE_XDIV+1
        bcs xd
        adc #MOUSE_XDIV
        sta subx
        lda mx
        beq xl
        dec mx
        inc m_moved
        bne xl
xd      lda dy
        clc
        adc suby
        sta suby
yl      lda suby
        bmi yn
        cmp #MOUSE_YDIV
        bcc yd
        sbc #MOUSE_YDIV
        sta suby
        lda my
        cmp #SCR_ROWS-1
        bcs yl
        inc my
        inc m_moved
        bne yl
yn      cmp #256-MOUSE_YDIV+1
        bcs yd
        adc #MOUSE_YDIV
        sta suby
        lda my
        beq yl
        dec my
        inc m_moved
        bne yl
yd      lda m_moved
        beq btn
        lda #1
        sta m_seen              ; show the pointer once the mouse is used
btn     lda TRIG0+1             ; 0 = pressed (TRIG0 for port 1: mport)
        eor #1
        and #1
        cmp m_btn
        beq done
        sta m_btn
        tax
        beq rel
        inc m_down
        lda #1
        sta m_seen
        rts
rel     inc m_up
done    rts
dx      dta 0
dy      dta 0
.endp

; ptr_show / ptr_hide: the pointer is an arrow drawn into the cell under the
; mouse. Font slot PTR_CHAR gets that cell's character with the arrow on top
; (and a one-pixel gap round it); the cell shows PTR_CHAR in a colour pair with
; the cell's own background. Hide it before drawing, show it after.
PTR_CHAR = $FF

.proc ptr_show
        lda m_seen
        beq x
        lda ptr_vis
        bne x
        jsr ptr_addr
        ldy #0
        lda (PTR),y
        sta ptr_ch
        iny
        lda (PTR),y
        sta ptr_save
        lda mx
        sta ptr_x
        lda my
        sta ptr_y
        lda #FONT_BANK          ; build the glyph
        jsr vbxe_bank
        lda ptr_ch
        sta SRC
        lda #0
        sta SRC+1
        asl SRC
        rol SRC+1
        asl SRC
        rol SRC+1
        asl SRC
        rol SRC+1
        lda SRC
        clc
        adc #<FONT_CPU
        sta SRC
        lda SRC+1
        adc #>FONT_CPU
        sta SRC+1
        ldy #7
g       lda (SRC),y
        and arrow_gap,y
        ora arrow_img,y
        sta FONT_CPU+PTR_CHAR*8,y
        dey
        bpl g
        jsr ptr_addr
        ldy #0
        lda #PTR_CHAR
        sta (PTR),y
        iny
        lda ptr_save            ; the arrow colour for this background
        cmp #ATTR_CELL
        bcc def
        cmp #ATTR_RANGE+1
        bcs def
        clc
        adc #$10
        bne st
def     lda #ATTR_CELL+$10
st      sta (PTR),y
        lda #1
        sta ptr_vis
x       rts
.endp

.proc ptr_hide
        lda ptr_vis
        beq x
        lda mx                  ; restore where it was drawn
        pha
        lda my
        pha
        lda ptr_x
        sta mx
        lda ptr_y
        sta my
        jsr ptr_addr
        ldy #0
        lda ptr_ch
        sta (PTR),y
        iny
        lda ptr_save
        sta (PTR),y
        pla
        sta my
        pla
        sta mx
        lda #0
        sta ptr_vis
x       rts
.endp

arrow_img dta $80, $C0, $E0, $F0, $F8, $E0, $B0, $18
arrow_gap dta $1F, $0F, $07, $03, $03, $03, $03, $03
ptr_ch  dta 0

; ptr_addr: PTR -> screen cell (mx, my), screen bank mapped
.proc ptr_addr
        lda #SCR_BANK
        jsr vbxe_bank
        ldx my
        lda mx
        asl @
        clc
        adc rowlo,x
        sta PTR
        lda rowhi,x
        adc #0
        sta PTR+1
        rts
.endp

mdx     dta 0                   ; counts from the interrupt
mdy     dta 0
mox     dta 0                   ; previous X lines << 2
moy     dta 0                   ; previous Y lines (bits 2-3)
subx    dta 0                   ; counts not yet a whole character
suby    dta 0
mx      dta 0                   ; pointer cell
my      dta 0
m_moved dta 0
m_down  dta 0
m_up    dta 0
m_btn   dta 0
m_seen  dta 0
ptr_vis dta 0
ptr_save dta 0
ptr_x   dta 0
ptr_y   dta 0
old_vtimr2 dta a(0)
