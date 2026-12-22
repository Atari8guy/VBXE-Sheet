; ---------------------------------------------------------------------------
; sound.asm - key click and error beep through the console speaker
; ---------------------------------------------------------------------------

; keyclick: the same click the OS makes for each key, if click_on is set
.proc keyclick
        lda click_on
        beq x
        ldx #$7F
lp      stx CONSOL
        stx WSYNC
        dex
        bpl lp
x       rts
.endp

click_on dta 1                  ; 1 = key click on (menu option in milestone 4)

; beep: short tone (about 0.1 s) for error messages
.proc beep
        ldy #0
        lda #0
lp      eor #8
        sta CONSOL
        ldx #6
w       sta WSYNC
        dex
        bne w
        dey
        bne lp
        rts
.endp
