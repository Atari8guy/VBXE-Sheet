; ---------------------------------------------------------------------------
; store.asm - the cell store in VBXE VRAM (milestone 3)
;
; Index: one 2-byte entry per cell, 128 x 255 = 64K at VRAM $10000.
;        Entry for (c, r) is at $10000 + r*256 + c*2: paragraph number, 0 = empty.
; Heap:  VRAM $20000-$7FFFF in 16-byte paragraphs (1-24575; 0 means none).
;        A record never crosses a 4K bank, so it can be read through the window
;        with one bank switch. Freed records go on a free list per size (1-9).
;
; Record (and cellbuf) layout, same flag/format bytes as a SynCalc cell:
;   +0 flag  +1 f1  +2 f2  +3 len (bit 7 = protect entry)
;   +4..+9  value (6-byte Atari BCD; numbers and, later, formula results)
;   +10..   payload: label text (ATASCII) or formula tokens, len & $7F bytes
;
; Callers set st_c, st_r. Every routine here leaves the screen bank mapped.
; ---------------------------------------------------------------------------

INDEX_BANK0 = $10
HEAP_BANK0  = $20
HEAP_PARAS  = $6000             ; 24576 paragraphs = 384K
REC_HDR     = 10                ; flag, f1, f2, len, 6-byte value

; store_init: clear the index, empty the heap
.proc store_init
        lda #INDEX_BANK0
        sta bank
bk      lda bank
        jsr vbxe_bank
        lda #<WIN
        sta PTR
        lda #>WIN
        sta PTR+1
        ldx #>WIN_SIZE          ; 16 pages
        lda #0
        tay
pg      sta (PTR),y
        iny
        bne pg
        inc PTR+1
        dex
        bne pg
        inc bank
        lda bank
        cmp #INDEX_BANK0+16
        bne bk
        ldx #9
        lda #0
fl      sta flist_lo,x
        sta flist_hi,x
        dex
        bpl fl
        lda #1                  ; paragraph 0 is "none"
        sta bump
        lda #0
        sta bump+1
        lda #<(HEAP_PARAS-1)
        sta free_paras
        lda #>(HEAP_PARAS-1)
        sta free_paras+1
        jsr calc_free_k
        jmp map_screen
bank    dta 0
.endp

map_screen
        lda #SCR_BANK
        jmp vbxe_bank

; idx_ptr: map the bank holding the index entry of (st_c, st_r); PTR -> entry
.proc idx_ptr
        lda st_r
        lsr @
        lsr @
        lsr @
        lsr @
        clc
        adc #INDEX_BANK0
        jsr vbxe_bank
        lda st_r
        and #$0F
        ora #>WIN
        sta PTR+1
        lda st_c
        asl @
        sta PTR
        rts
.endp

; para_ptr: map paragraph cp; PTR -> its first byte
.proc para_ptr
        lda cp+1
        clc
        adc #HEAP_BANK0
        jsr vbxe_bank
        lda cp
        asl @
        asl @
        asl @
        asl @
        sta PTR
        lda cp
        lsr @
        lsr @
        lsr @
        lsr @
        ora #>WIN
        sta PTR+1
        rts
.endp

; cell_exists: Z clear if (st_c, st_r) has a cell
.proc cell_exists
        jsr idx_ptr
        ldy #0
        lda (PTR),y
        iny
        ora (PTR),y
        php
        jsr map_screen
        plp
        rts
.endp

; cell_get: copy cell (st_c, st_r) into cellbuf. C clear = found, C set = empty
.proc cell_get
        jsr idx_ptr
        ldy #0
        lda (PTR),y
        sta cp
        iny
        lda (PTR),y
        sta cp+1
        ora cp
        beq empty
        jsr para_ptr
        ldy #3
        lda (PTR),y
        and #$7F
        clc
        adc #REC_HDR
        sta n
        ldy #0
cpy1    lda (PTR),y
        sta cellbuf,y
        iny
        cpy n
        bne cpy1
        jsr map_screen
        clc
        rts
empty   jsr map_screen
        sec
        rts
n       dta 0
.endp

; cell_erase: remove cell (st_c, st_r) if there is one, freeing its record
.proc cell_erase
        jsr idx_ptr
        ldy #0
        lda (PTR),y
        sta cp
        iny
        lda (PTR),y
        sta cp+1
        ora cp
        beq done
        lda #0                  ; clear the index entry
        sta (PTR),y
        ldx #1
        stx dirty
        dey
        sta (PTR),y
        jsr para_ptr            ; size of the record being freed
        ldy #3
        lda (PTR),y
        and #$7F
        jsr rec_paras
        tax
        ldy #0                  ; link into the free list for its size
        lda flist_lo,x
        sta (PTR),y
        iny
        lda flist_hi,x
        sta (PTR),y
        lda cp
        sta flist_lo,x
        lda cp+1
        sta flist_hi,x
        txa
        clc
        adc free_paras
        sta free_paras
        bcc f1
        inc free_paras+1
f1      jsr calc_free_k
done    jmp map_screen
.endp

; cell_put: store cellbuf at (st_c, st_r), replacing any old cell.
; C set = out of memory (old cell is gone, nothing stored)
.proc cell_put
        lda #1                  ; the sheet now differs from its file
        sta dirty
        jsr cell_erase
        lda cellbuf+3
        and #$7F
        jsr rec_paras
        sta sz
        jsr alloc
        bcs full
        jsr para_ptr
        lda cellbuf+3
        and #$7F
        clc
        adc #REC_HDR
        sta n
        ldy #0
cpy1    lda cellbuf,y
        sta (PTR),y
        iny
        cpy n
        bne cpy1
        jsr idx_ptr
        ldy #0
        lda cp
        sta (PTR),y
        iny
        lda cp+1
        sta (PTR),y
        ldx st_c                ; grow the used area (recalc covers only this)
        inx
        cpx used_c
        bcc u1
        stx used_c
u1      ldx st_r
        inx
        cpx used_r
        bcc u2
        stx used_r
u2      jsr calc_free_k
        jsr map_screen
        clc
        rts
full    jsr map_screen
        sec
        rts
n       dta 0
.endp

; rec_paras: A = payload length -> A = record size in paragraphs (1-9)
.proc rec_paras
        clc
        adc #REC_HDR+15
        lsr @
        lsr @
        lsr @
        lsr @
        rts
.endp

; alloc: sz paragraphs -> cp. C set = full
.proc alloc
        ldx sz
        lda flist_lo,x
        ora flist_hi,x
        beq bmp
        lda flist_lo,x          ; reuse a freed record of the same size
        sta cp
        lda flist_hi,x
        sta cp+1
        jsr para_ptr
        ldx sz
        ldy #0
        lda (PTR),y
        sta flist_lo,x
        iny
        lda (PTR),y
        sta flist_hi,x
        jmp take
bmp     lda bump                ; would it cross a 4K bank? then skip to the next
        clc
        adc sz
        bcc fits
        beq fits
        lda #0                  ; the 1-8 paragraphs left in this bank
        sec
        sbc bump
        sta waste
        lda bump                ; become a free block of that size
        sta cp
        lda bump+1
        sta cp+1
        jsr para_ptr
        ldx waste
        ldy #0
        lda flist_lo,x
        sta (PTR),y
        iny
        lda flist_hi,x
        sta (PTR),y
        lda cp
        sta flist_lo,x
        lda cp+1
        sta flist_hi,x
        lda #0
        sta bump
        inc bump+1
fits    lda bump+1
        cmp #>HEAP_PARAS
        bcs full
        lda bump
        sta cp
        lda bump+1
        sta cp+1
        lda bump
        clc
        adc sz
        sta bump
        bcc take
        inc bump+1
take    lda free_paras
        sec
        sbc sz
        sta free_paras
        bcs t1
        dec free_paras+1
t1      clc
        rts
full    sec
        rts
waste   dta 0
.endp

; calc_free_k: free_k = free_paras / 64
.proc calc_free_k
        lda free_paras
        sta free_k
        lda free_paras+1
        sta free_k+1
        ldx #6
sh      lsr free_k+1
        ror free_k
        dex
        bne sh
        rts
.endp

; store state
st_c    dta 0
st_r    dta 0
used_c  dta 0                   ; columns 0..used_c-1 and rows 0..used_r-1
used_r  dta 0                   ; hold every cell ever stored
cp      dta a(0)
sz      dta 0
bump    dta a(0)
free_paras dta a(0)
flist_lo .ds 10
flist_hi .ds 10
cellbuf .ds REC_HDR+128
