; Autor reseni: nela cedidlova xcedidn00

; Projekt 2 - INP 2025
; Souhlaskove modulovana samohlaskova sifra na architekture MIPS64

; DATA SEGMENT
                .data
msg:            .asciiz "nelacedidlova" ; sem doplnte vase "jmenoprijmeni"
cipher:         .space  31 ; misto pro zapis zasifrovaneho textu
; zde si muzete nadefinovat vlastni promenne ci konstanty,
; napr. hodnoty posuvu pro jednotlive znaky sifrovacho klice


params_sys5:    .space  8 ; misto pro ulozeni adresy pocatku
                          ; retezce pro vypis pomoci syscall 5
                          ; (viz nize "funkce" print_string)

; CODE SEGMENT
                .text

main:           ; ZDE NAHRADTE KOD VASIM RESENIM

                daddi r5, r0, msg       ;puvodni string
                daddi r6, r0, cipher    ;zasifrovany string
                daddi r7, r0, 122       ;defaultni souhlaska pokud je prvni znak stringu samohlaska

        LOOP:
                lbu r4, 0(r5)
                BEQ r4, r0, DONE
                daddi r8, r0, 97
                BEQ r8, r4, SAMO
                daddi r8, r0, 101
                BEQ r8, r4, SAMO
                daddi r8, r0, 105
                BEQ r8, r4, SAMO
                daddi r8, r0, 111
                BEQ r8, r4, SAMO
                daddi r8, r0, 117
                BEQ r8, r4, SAMO
                daddi r8, r0, 121
                BEQ r8, r4, SAMO
                sb r4, 0(r6)
                dadd r7, r4, r0     ;ulozim si nove nactenou souhlasku

        ZASIF:  ;zasifrovano
                
                daddi r5, r5, 1
                daddi r6, r6, 1
                j LOOP

        SAMO:   ;sifrovani - r8 = aktualni samohlaska
                daddi r9, r7, -97        ;souhlaska - 'a'
                daddi r9, r9, 1          ;L-> + 1
                dadd r8, r8, r9         ;samohlaska + offset
                slti r10, r8, 123        ;je zasifrovana samohlaska vetsi jak 122(z)?
                BNE r10, r0, OVER        ;pokud je mensi, nechavam tak
                daddi r8, r8, -26
        OVER:
                sb r8, 0(r6)           

                j ZASIF
                
        DONE:
                sb r0, 0(r6)
                daddi r4, r0, cipher
                jal print_string

; NASLEDUJICI KOD NEMODIFIKUJTE!

                syscall 0   ; halt

print_string:   ; adresa retezce se ocekava v r4
                sw      r4, params_sys5(r0)
                daddi   r14, r0, params_sys5    ; adr pro syscall 5 musi do r14
                syscall 5   ; systemova procedura - vypis retezce na terminal
                jr      r31 ; return - r31 je urcen na return address
