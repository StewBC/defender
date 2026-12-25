                        copy    src/globals.asm                                ; Share the screen and world dimensions

GAMEDATA                DATA                                                   ; Tables shared by the drawing routines

; IIgs palette words stored little-endian, comment order RGB.
; Each word is $0RGB, with four bits per component. Read the low byte first.
; For instance, the third pair of bytes 00 0F gives $0F00, full red. A
; screen pixel holds the index of a colour in this table.
dt_palette              dc      h'0000FF0F000FFF000F0FF0000F00F00F'            ; Slots 0..7 start with black, white and red
                        dc      h'880F99096309C0065A06A600970F6308'            ; Slots 8..15 include grey stars and brown rock

; Instead of multiplying the row by 160 every time we draw, let Orca/M work
; out all 200 addresses here. Each entry is a word, so double Y before
; looking it up. Add X / 2 to select the byte on that row.
; For example, pixel (10,32) uses entry 32 at offset 64. The row starts at
; $3400. Five more bytes take us to $3405 in bank $01.
dt_rows                 dc      i2'$2000+0*160'                                ; Top left of the picture in bank $01
                        dc      i2'$2000+1*160'                                ; Next row starts 160 bytes farther on
                        dc      i2'$2000+2*160'
                        dc      i2'$2000+3*160'
                        dc      i2'$2000+4*160'                                ; Top of the scanner frame
                        dc      i2'$2000+5*160'                                ; White bar above the current view
                        dc      i2'$2000+6*160'
                        dc      i2'$2000+7*160'
                        dc      i2'$2000+8*160'
                        dc      i2'$2000+9*160'                                ; First row available for scanner blips
                        dc      i2'$2000+10*160'                               ; Top of the spare ship strip
                        dc      i2'$2000+11*160'
                        dc      i2'$2000+12*160'
                        dc      i2'$2000+13*160'
                        dc      i2'$2000+14*160'
                        dc      i2'$2000+15*160'
                        dc      i2'$2000+16*160'
                        dc      i2'$2000+17*160'
                        dc      i2'$2000+18*160'
                        dc      i2'$2000+19*160'
                        dc      i2'$2000+20*160'                               ; First of eight miniature mountain rows
                        dc      i2'$2000+21*160'
                        dc      i2'$2000+22*160'
                        dc      i2'$2000+23*160'
                        dc      i2'$2000+24*160'
                        dc      i2'$2000+25*160'
                        dc      i2'$2000+26*160'
                        dc      i2'$2000+27*160'                               ; Bottom of the miniature ridge
                        dc      i2'$2000+28*160'                               ; Last blip row, just above the bracket ends
                        dc      i2'$2000+29*160'
                        dc      i2'$2000+30*160'                               ; White bar below the current view
                        dc      i2'$2000+31*160'                               ; Last row of the HUD
                        dc      i2'$2000+32*160'                               ; First row where the ship can fly
                        dc      i2'$2000+33*160'
                        dc      i2'$2000+34*160'                               ; Top of the star field
                        dc      i2'$2000+35*160'
                        dc      i2'$2000+36*160'
                        dc      i2'$2000+37*160'
                        dc      i2'$2000+38*160'
                        dc      i2'$2000+39*160'
                        dc      i2'$2000+40*160'
                        dc      i2'$2000+41*160'
                        dc      i2'$2000+42*160'
                        dc      i2'$2000+43*160'
                        dc      i2'$2000+44*160'
                        dc      i2'$2000+45*160'
                        dc      i2'$2000+46*160'
                        dc      i2'$2000+47*160'
                        dc      i2'$2000+48*160'
                        dc      i2'$2000+49*160'
                        dc      i2'$2000+50*160'
                        dc      i2'$2000+51*160'
                        dc      i2'$2000+52*160'
                        dc      i2'$2000+53*160'
                        dc      i2'$2000+54*160'
                        dc      i2'$2000+55*160'
                        dc      i2'$2000+56*160'
                        dc      i2'$2000+57*160'
                        dc      i2'$2000+58*160'                               ; Top of ATTACK WAVE on a clear
                        dc      i2'$2000+59*160'
                        dc      i2'$2000+60*160'
                        dc      i2'$2000+61*160'
                        dc      i2'$2000+62*160'
                        dc      i2'$2000+63*160'
                        dc      i2'$2000+64*160'
                        dc      i2'$2000+65*160'
                        dc      i2'$2000+66*160'
                        dc      i2'$2000+67*160'
                        dc      i2'$2000+68*160'
                        dc      i2'$2000+69*160'
                        dc      i2'$2000+70*160'
                        dc      i2'$2000+71*160'                               ; COMPLETED begins here
                        dc      i2'$2000+72*160'
                        dc      i2'$2000+73*160'
                        dc      i2'$2000+74*160'
                        dc      i2'$2000+75*160'
                        dc      i2'$2000+76*160'
                        dc      i2'$2000+77*160'
                        dc      i2'$2000+78*160'
                        dc      i2'$2000+79*160'
                        dc      i2'$2000+80*160'
                        dc      i2'$2000+81*160'
                        dc      i2'$2000+82*160'
                        dc      i2'$2000+83*160'
                        dc      i2'$2000+84*160'
                        dc      i2'$2000+85*160'
                        dc      i2'$2000+86*160'
                        dc      i2'$2000+87*160'
                        dc      i2'$2000+88*160'
                        dc      i2'$2000+89*160'                               ; Player name above a two-player GAME OVER
                        dc      i2'$2000+90*160'
                        dc      i2'$2000+91*160'
                        dc      i2'$2000+92*160'
                        dc      i2'$2000+93*160'
                        dc      i2'$2000+94*160'
                        dc      i2'$2000+95*160'
                        dc      i2'$2000+96*160'
                        dc      i2'$2000+97*160'                               ; Turn announcement or solo GAME OVER
                        dc      i2'$2000+98*160'
                        dc      i2'$2000+99*160'
                        dc      i2'$2000+100*160'                              ; Halfway down the screen
                        dc      i2'$2000+101*160'
                        dc      i2'$2000+102*160'                              ; Starting row of the hull
                        dc      i2'$2000+103*160'
                        dc      i2'$2000+104*160'
                        dc      i2'$2000+105*160'                              ; Second line of a two-player GAME OVER
                        dc      i2'$2000+106*160'
                        dc      i2'$2000+107*160'
                        dc      i2'$2000+108*160'                              ; BONUS X 100 starts here
                        dc      i2'$2000+109*160'
                        dc      i2'$2000+110*160'
                        dc      i2'$2000+111*160'
                        dc      i2'$2000+112*160'
                        dc      i2'$2000+113*160'
                        dc      i2'$2000+114*160'
                        dc      i2'$2000+115*160'
                        dc      i2'$2000+116*160'
                        dc      i2'$2000+117*160'                              ; Top of the eight-row survivor strip
                        dc      i2'$2000+118*160'
                        dc      i2'$2000+119*160'
                        dc      i2'$2000+120*160'
                        dc      i2'$2000+121*160'
                        dc      i2'$2000+122*160'
                        dc      i2'$2000+123*160'                              ; Lowest row used by the stars
                        dc      i2'$2000+124*160'                              ; Bottom of that strip, just above the summit
                        dc      i2'$2000+125*160'                              ; Highest summit the hull can fly through
                        dc      i2'$2000+126*160'
                        dc      i2'$2000+127*160'
                        dc      i2'$2000+128*160'
                        dc      i2'$2000+129*160'
                        dc      i2'$2000+130*160'
                        dc      i2'$2000+131*160'
                        dc      i2'$2000+132*160'
                        dc      i2'$2000+133*160'
                        dc      i2'$2000+134*160'
                        dc      i2'$2000+135*160'
                        dc      i2'$2000+136*160'
                        dc      i2'$2000+137*160'
                        dc      i2'$2000+138*160'
                        dc      i2'$2000+139*160'
                        dc      i2'$2000+140*160'
                        dc      i2'$2000+141*160'
                        dc      i2'$2000+142*160'
                        dc      i2'$2000+143*160'
                        dc      i2'$2000+144*160'
                        dc      i2'$2000+145*160'
                        dc      i2'$2000+146*160'
                        dc      i2'$2000+147*160'
                        dc      i2'$2000+148*160'
                        dc      i2'$2000+149*160'
                        dc      i2'$2000+150*160'
                        dc      i2'$2000+151*160'
                        dc      i2'$2000+152*160'
                        dc      i2'$2000+153*160'
                        dc      i2'$2000+154*160'
                        dc      i2'$2000+155*160'
                        dc      i2'$2000+156*160'
                        dc      i2'$2000+157*160'
                        dc      i2'$2000+158*160'
                        dc      i2'$2000+159*160'
                        dc      i2'$2000+160*160'
                        dc      i2'$2000+161*160'
                        dc      i2'$2000+162*160'
                        dc      i2'$2000+163*160'
                        dc      i2'$2000+164*160'
                        dc      i2'$2000+165*160'
                        dc      i2'$2000+166*160'
                        dc      i2'$2000+167*160'
                        dc      i2'$2000+168*160'
                        dc      i2'$2000+169*160'
                        dc      i2'$2000+170*160'
                        dc      i2'$2000+171*160'
                        dc      i2'$2000+172*160'
                        dc      i2'$2000+173*160'
                        dc      i2'$2000+174*160'
                        dc      i2'$2000+175*160'
                        dc      i2'$2000+176*160'
                        dc      i2'$2000+177*160'
                        dc      i2'$2000+178*160'
                        dc      i2'$2000+179*160'
                        dc      i2'$2000+180*160'
                        dc      i2'$2000+181*160'
                        dc      i2'$2000+182*160'
                        dc      i2'$2000+183*160'                              ; Last row reserved for the intact ridge
                        dc      i2'$2000+184*160'
                        dc      i2'$2000+185*160'
                        dc      i2'$2000+186*160'
                        dc      i2'$2000+187*160'
                        dc      i2'$2000+188*160'
                        dc      i2'$2000+189*160'
                        dc      i2'$2000+190*160'
                        dc      i2'$2000+191*160'
                        dc      i2'$2000+192*160'
                        dc      i2'$2000+193*160'
                        dc      i2'$2000+194*160'                              ; Lowest top row for a six-pixel ship
                        dc      i2'$2000+195*160'
                        dc      i2'$2000+196*160'
                        dc      i2'$2000+197*160'
                        dc      i2'$2000+198*160'
                        dc      i2'$2000+199*160'                              ; Last 160 bytes before the scan line controls

; Eight screen widths, two rows of knots per screen, Y measured down.
; The main summit at X 16 rises from the shoulder across the seam.
; The next screen has low terraces leading into the eastern ridges.
; Each number gives a height every eight pixels. terrainInit fills the seven
; gaps after each point, joining the last 141 back up to 136 at X 0. The
; scanner samples that same expanded line every 16 pixels.
dt_ground               dc      i2'136,130,125,131,137,140,145,151,156,161,165,163,168,174,179,177,181,178,180,180'
                        dc      i2'180,180,180,180,182,182,182,182,182,182,181,179,179,179,175,175,175,175,175,175'
                        dc      i2'182,182,182,182,182,182,177,177,177,177,177,177,177,177,177,177,175,175,175,175'
                        dc      i2'175,175,175,182,182,182,182,182,178,174,172,175,170,167,163,165,168,166,169,172'
                        dc      i2'174,174,175,171,168,172,170,166,160,164,167,169,173,176,175,170,166,161,156,152'
                        dc      i2'157,162,164,169,172,176,181,182,182,182,182,182,182,182,182,182,178,175,173,173'
                        dc      i2'173,173,178,176,173,170,166,167,164,167,170,168,172,176,180,180,175,175,180,181'
                        dc      i2'181,181,181,181,181,181,181,181,181,181,181,180,178,178,178,176,174,173,170,171'
                        dc      i2'168,167,164,161,157,154,150,157,160,165,170,169,170,173,173,173,176,179,182,182'
                        dc      i2'182,181,181,178,178,178,178,178,178,180,182,182,182,182,182,181,180,176,172,169'
                        dc      i2'166,161,165,168,172,174,177,182,182,182,182,182,182,182,182,182,182,182,182,182'
                        dc      i2'182,182,182,182,182,182,182,182,182,182,182,182,182,182,182,182,180,176,173,169'
                        dc      i2'165,163,160,156,150,150,150,151,155,159,164,169,172,174,178,182,182,181,179,177'
                        dc      i2'177,177,177,177,177,177,177,177,180,182,180,177,174,171,168,164,164,168,173,176'
                        dc      i2'180,182,182,182,182,182,182,182,179,179,179,179,181,181,181,181,182,180,182,182'
                        dc      i2'182,181,177,178,174,171,168,166,162,164,159,154,149,150,151,149,150,151,146,141'

; Scatter neighbouring phases across the sky. Even X makes the camera
; parity select the same SHR nibble for the whole field.
; Match the first X with the first Y and so on. No two stars share a row, so
; changing one byte for a star can't wipe out another. The pattern repeats
; once per screen as the camera moves.
dt_star_x               dc      i2'130,284,296,54,158,264,306,8,212,278,196,112,248'
                        dc      i2'156,170,98,24,80,232,14,184,12,198,44,70'   ; Remaining 12 of the 25 horizontal positions
dt_star_y               dc      i2'77,100,85,104,96,79,61,40,66,37,43,120,114'
                        dc      i2'123,63,57,90,34,94,117,82,74,111,52,70'     ; Last star in the lists is at (70,70)

                        END
