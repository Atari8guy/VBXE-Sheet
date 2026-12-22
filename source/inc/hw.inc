; ---------------------------------------------------------------------------
; hw.inc - Atari OS and hardware equates used by VBXE Sheet
; ---------------------------------------------------------------------------

; OS vectors and shadows
CIOV    = $E456         ; central I/O entry
RTCLOK  = $12           ; 3-byte frame counter ($12,$13,$14)
SDMCTL  = $022F         ; shadow of DMACTL
SDLSTL  = $0230         ; shadow display list pointer (lo)
SDLSTH  = $0231         ; shadow display list pointer (hi)
COLOR4  = $02C8         ; shadow of COLBK (background)
CH      = $02FC         ; last key pressed ($FF = none)
MEMLO   = $02E7         ; bottom of free RAM (set by DOS)

; IOCB 0 (screen editor)
ICCOM   = $0342
ICBAL   = $0344
ICBAH   = $0345
ICBLL   = $0348
ICBLH   = $0349
ICAX1   = $034A
ICAX2   = $034B

CIO_OPEN    = $03
CIO_PUTREC  = $09
CIO_PUTCHR  = $0B
CIO_CLOSE   = $0C

; sound
CONSOL  = $D01F         ; bit 3 drives the keyboard speaker
WSYNC   = $D40A         ; write: wait for the end of the scanline

; OS ROM character set (internal code order, 128 chars x 8 bytes)
ROMFONT = $E000

; key codes (as read from CH)
KEY_ESC = $1C
