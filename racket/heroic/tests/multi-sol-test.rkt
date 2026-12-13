#lang racket/base
;; Issue #219: the windmill route over two sols on a 500 Wh bank, in the real game (headless Godot, Jolt at 120 Hz), against the numbers
;; worked in docs/plans/multi-sol-plan.md. The build is e2e-route-test.rkt's (the windmill and a four-stage 256:1 train at (180, 105) in
;; lonely-rover-e2e, the salvaged motor shafted to the last pinion and wired to the found bank); the found bank is set to 500 Wh at load
;; (the world's own is 25 Wh). A chain of sleeps measures at the wakes (a machine trace writes no rows inside a paused sleep):
;;   noon sol 1 -> 02:49 sol 2, live through the pass; dawn sol 2; noon sol 2; 17:05 sol 2; 02:54 sol 3, live through the pass; dawn sol 3.
;; Predictions (worked first; the vault's numbers are tests/HeroicInventions.Sim.Tests/MultiSolVaultTests.cs, the C# sim alone):
;;  - the noon sleep holds the found motor at an estimate, 33.0 W (measured by a probe before this test: the bank is cold, so it has no
;;    steady rate); the cells pass 0 C at 20:08 on sol 1 (30,130 s) and never leave 0-45 C again, so the bank takes 33 W x 24,670 s = 226.1 Wh
;;    by the 54,800 s wake;
;;  - live through the pass at 03:00 on sol 2 it charges about 140 W in the gusts: about 259 Wh at the pass, short of 500, so NO call on sol 2;
;;  - the second sleep holds the windmill at P2, read from its [sleep] line (its settled power, or the estimate when the gusts never settled),
;;    with the cells in range throughout, so the bank is full at t2 + (500 - c2) x 3,600 / P2, before dawn for any P2 over 59 W; 500 Wh at
;;    dawn on sol 2 and on sol 3 (measured 2026-12-12: P2 83.1 W settled, full at 05:48 on sol 2);
;;  - the rock is heated again on sol 2 (32.0 C at dawn, 156.3 at noon, 168.5 at 17:05) and the call goes out at 03:00 on sol 3.
;; About 12 minutes. Skipped when Godot is not installed.
(require rackunit racket/list racket/match racket/system racket/port racket/string racket/file racket/runtime-path
         (only-in heroic/godothost godot-available? godot-binary))

(define-runtime-path game-dir "../../../game")

(define (at frame key) (cadr (assq key (cdr frame))))
(define (first-frame run pred) (for/first ([f run] #:when (pred f)) f))
(define (frame-at run t) (or (first-frame run (λ (f) (>= (car f) t))) (error 'frame-at "no frame at or after ~a s" t)))

(define sol-seconds 88775.0)
(define hour (/ sol-seconds 24))
(define pass-2 (* 15 hour))                    ; 03:00 on sol 2: 55,484.4 s
(define pass-3 (+ pass-2 sol-seconds))         ; 03:00 on sol 3: 144,259.4 s
;; a rover-log clock, "sol N HH:MM", as seconds from noon on sol 1
(define (log-seconds sol hh mm) (* hour (+ (* 24 (- sol 1)) hh (/ mm 60) -12)))

(define (run-game env-list)
  (define env (environment-variables-copy (current-environment-variables)))
  (environment-variables-set! env #"HEROIC_WORLD" #"lonely-rover-e2e")
  (for ([kv env-list]) (environment-variables-set! env (string->bytes/utf-8 (car kv)) (string->bytes/utf-8 (cdr kv))))
  (string-split
   (parameterize ([current-directory game-dir] [current-environment-variables env])
     (with-output-to-string (λ () (system* godot-binary "--headless" "--fixed-fps" "120" "--path" "."))))
   "\n"))

(define (trace-frames path) (if (file-exists? path) (call-with-input-file path (λ (in) (for/list ([f (in-port read in)]) f))) '()))

(define dir (make-temporary-file "multi-sol~a" 'directory))
(define (p f) (path->string (build-path dir f)))

;; the player's build, as e2e-route-test.rkt has it
(define (stage name-w name-p x z prev)
  (list (format "build (wheel ~a #:catalogue involute-gear-m5-72 #:at (~a 11 ~a))" name-w x z)
        (format "build (arbor ~a ~a)" prev name-w)
        (format "build (wheel ~a #:catalogue involute-gear-m5-18 #:at (~a 11 ~a))" name-p (+ x 0.225) z)
        (format "build (mesh ~a ~a)" name-w name-p)))
(define build-steps
  (string-join
   (append '("build (post tower #:at (0.45 0 -1.45) #:size-y 10.6 #:size-x 0.6 #:size-z 0.6)" "build (windmill sails #:at (0 11 0))")
           (stage "wheel-a" "pinion-b" 0 -1.3 "sails")
           (stage "wheel-b" "pinion-c" 0.225 -1.4 "pinion-b")
           (stage "wheel-c" "pinion-d" 0.45 -1.5 "pinion-c")
           (stage "wheel-d" "pinion-e" 0.675 -1.6 "pinion-d"))
   "; "))
(define links "(links 1.0 (link drive-1 shaft (from built-1 pinion-e) (to motors rotor) (ratio 1)) (link wire-1 wire (from motors motor) (to battery-bank bank)))")

;; the wakes: the C# table's times (MultiSolVaultTests), so a wake's first frame is the worked one
(define chain
  (string-join
   ;; `waitsim T` waits for the machine's clock to reach T s (absolute, not a duration): each one here watches live after its wake
   '("sleep until scene.elapsed above 54800 limit 60000 paused" "waitsim 55600"     ; 02:49 sol 2, live through the pass (55,484 s)
     "sleep until scene.elapsed above 70237 limit 20000 paused" "waitsim 70257"     ; dawn sol 2
     "sleep until scene.elapsed above 88775 limit 20000 paused" "waitsim 88795"     ; noon sol 2
     "sleep until scene.elapsed above 107600 limit 20000 paused" "waitsim 107620"   ; 17:05 sol 2
     "sleep until scene.elapsed above 143900 limit 40000 paused" "waitsim 144300"   ; 02:54 sol 3, live through the pass (144,259 s)
     "sleep until scene.elapsed above 159012 limit 20000 paused" "waitsim 159100")  ; dawn sol 3; HEROIC_QUIT_AFTER_SIM_SECONDS ends it
   "; "))
;; not the scripted `quit` step: it ends the game without flushing the machine traces (measured 2026-12-12: each trace lost its unflushed
;; tail, cut at a 4 KB block), where the quit after sim seconds writes them out

(when (godot-available?)
  (define built
    (run-game `(("HEROIC_INPUT" . ,(string-append "wait 360; build new 180 105; " build-steps "; build done; build list; waitsim 30; rover save " (p "a.save") "; quit")))))
  (define wired-save (p "wired.save"))
  (display-to-file (string-replace (file->string (p "a.save")) "(links 1.0)" links) wired-save)
  (define trace (p "t"))
  (define lines
    (run-game `(("HEROIC_LOAD" . ,wired-save) ("HEROIC_SET" . "battery-bank:bank capacity 500") ("HEROIC_INPUT" . ,chain)
                ("HEROIC_QUIT_AFTER_SIM_SECONDS" . "159060") ("HEROIC_TRACE" . ,trace) ("HEROIC_TRACE_DT" . "10"))))
  (define bank (trace-frames (string-append trace ".battery-bank")))
  (define vault (trace-frames (string-append trace ".vault")))
  (define (has? rx) (for/or ([l lines]) (regexp-match? rx l)))
  (define (matching rx) (filter (λ (l) (regexp-match? rx l)) lines))
  ;; the watts each paused sleep held the motor at, in order: (watts estimated?)
  (define holds
    (for/list ([l lines] #:when (regexp-match? #rx"^\\[sleep\\] Machines paused" l))
      (match (regexp-match #rx"motor: ([0-9.]+) W into bank \\((estimated)?" l)
        [(list _ w est) (list (string->number w) (and est #t))]
        [_ (list 0 #f)])))
  (with-output-to-file (p "run.log") (λ () (for-each displayln lines)))
  (printf "MULTI-SOL: the game's log is ~a; held ~a\n" (p "run.log") holds)

  (test-case "the player's windmill is built and saved, and loads wired, with the found bank set to 500 Wh"
    (check-true (for/or ([l built]) (regexp-match? #rx"^\\[build\\] built-1: design .*pinion-e:wheel; running 10 parts$" l)))
    (check-true (has? #rx"^\\[links\\] restored 2 link\\(s\\) from the save: drive-1 \\(shaft\\), wire-1 \\(wire\\)"))
    (check-true (has? #rx"^\\[zones\\] battery-bank.cells joined vault.vault"))
    (check-false (has? #rx"HEROIC_SET") "the capacity setting took")
    (check-= (at (first bank) 'bank.capacity) 500 1e-9 "Wh"))

  (test-case "the cells come into the charging range once, at about 20:08 on sol 1, and never leave it"
    (define into (matching #rx"bank is back in its charging range"))
    (check-equal? (length into) 1 (format "~a" into))
    (match (regexp-match #rx"^\\[log\\] sol ([0-9]+) ([0-9]+):([0-9]+) " (first into))
      [(list _ s h m) (check-= (log-seconds (string->number s) (string->number h) (string->number m)) 30130 130 "s (worked 30,130: 20:08)")])
    (check-equal? (matching #rx"left its charging range") '() "not once in two sols")
    (for ([f bank] #:when (> (car f) 30200))
      (check-true (< 0 (at f 'cells.temperature) 45) (format "cells ~a C at ~a s" (at f 'cells.temperature) (car f)))))

  (test-case "the first night: held at the 33 W estimate, 226 Wh by 02:49 on sol 2, and no call at the sol-2 pass"
    (match-define (list w1 est1) (first holds))
    (check-true est1 "an estimate: the bank was cold, so no steady rate yet")
    (check-= w1 33.0 0.5 "W")
    (define woke (frame-at bank 54800))
    (define worked (* w1 (- 54800 30130) (/ 1 3600)))
    (printf "MULTI-SOL night 1: ~a W held; ~a Wh at ~a s (worked ~a); cells ~a C\n" w1 (at woke 'bank.charge) (car woke) worked (at woke 'cells.temperature))
    (check-= (at woke 'bank.charge) worked 1.5 "Wh at the wake")
    (check-= (at woke 'cells.temperature) 14.504 0.05 "C (the C# sim: 14.504)")
    (define before-pass (last (filter (λ (f) (< (car f) pass-2)) bank)))
    (printf "MULTI-SOL pass sol 2: ~a Wh at ~a s\n" (at before-pass 'bank.charge) (car before-pass))
    (check-true (< 240 (at before-pass 'bank.charge) 290) "about 259 Wh at the pass: short of 500")
    (for ([f bank] #:when (< (car f) pass-3)) (check-= (at f 'bank.won) 0 0 (format "no call before sol 3's pass (~a s)" (car f)))))

  (test-case "the second sleep holds the windmill's settled power and fills the bank before dawn on sol 2"
    ;; held at its settled power if ten charging seconds in a row fell within 5% of their mean in the gusts, else at the estimate from
    ;; the wind and the train: measured 2026-12-12, 83.1 W settled (a probe's gusts settled between 106 and 172 W). Any hold over 59 W fills
    ;; the bank before dawn
    (match-define (list w2 est2) (second holds))
    (check-true (< 60 w2 200) (format "~a W (~a)" w2 (if est2 "estimated" "settled")))
    (define t2 (car (last (filter (λ (f) (<= (car f) 55610)) bank))))    ; the last frame before the second sleep (at 55,600 s)
    (define c2 (at (frame-at bank t2) 'bank.charge))
    (define worked-full (+ t2 (/ (* (- 500 c2) 3600) w2)))
    (define full-line (first (matching #rx"bank is full \\(500.0 Wh\\)")))
    (match-define (list _ s h m) (regexp-match #rx"^\\[log\\] sol ([0-9]+) ([0-9]+):([0-9]+) " full-line))
    (define full-at (log-seconds (string->number s) (string->number h) (string->number m)))
    (printf "MULTI-SOL night 1 cont.: ~a Wh at ~a s, held ~a W: full worked at ~a s, logged ~a (~a)\n" c2 t2 w2 worked-full full-at full-line)
    (check-= full-at worked-full 400 "s (the log's clock is to the minute, and one frame of a paused sleep can cover several)")
    (define dawn (frame-at bank 70237))
    (check-= (at dawn 'bank.charge) 500 1e-6 "Wh at dawn on sol 2")
    (check-= (at dawn 'cells.temperature) 13.557 0.05 "C (the C# sim: 13.557)"))

  (test-case "the rock is heated again on sol 2, and the cells follow the C# sim's vault"
    (for ([w '((70237 13.557 32.0) (88775 21.257 156.3) (107600 31.856 168.5) (143900 34.491 109.7))])
      (match-define (list t cells rock) w)
      (define b (frame-at bank t))
      (define v (frame-at vault t))
      (printf "MULTI-SOL ~a s: cells ~a C (C# ~a), rock ~a C (C# ~a), ~a Wh\n" (car b) (at b 'cells.temperature) cells (at v 'rock.temperature) rock (at b 'bank.charge))
      (check-= (at b 'cells.temperature) cells 0.05 (format "C at ~a s" t))
      (check-= (at v 'rock.temperature) rock 0.5 (format "rock C at ~a s" t))
      (check-= (at b 'bank.charge) 500 1e-6 (format "Wh at ~a s" t)))
    (check-true (> (- (at (frame-at vault 107600) 'rock.temperature) (at (frame-at vault 70237) 'rock.temperature)) 100)
                "the mirror heats the rock by more than 100 K from dawn to 17:05"))

  (test-case "the call goes out at 03:00 on sol 3, and the bank is full again at dawn"
    (define won (first-frame bank (λ (f) (> (at f 'bank.won) 0.5))))
    (printf "MULTI-SOL the call: ~a s, sol ~a, ~a h, cells ~a C\n" (car won) (at won 'scene.sol) (at won 'scene.time) (at won 'cells.temperature))
    (check-true (<= pass-3 (car won) (+ pass-3 11)) (format "the call at ~a s; the sol-3 pass opens at ~a s" (car won) pass-3))
    (check-= (at won 'scene.sol) 3 0)
    (check-= (at won 'cells.temperature) 34.474 0.1 "C (the C# sim: 34.474)")
    (check-true (has? #rx"win: The call went out from bank on sol 3 at 03:00"))
    (define dawn (frame-at bank 159012))
    (printf "MULTI-SOL dawn sol 3: ~a s, ~a Wh, cells ~a C\n" (car dawn) (at dawn 'bank.charge) (at dawn 'cells.temperature))
    (check-= (at dawn 'bank.charge) 500 1e-6 "Wh at dawn on sol 3")
    (check-= (at dawn 'cells.temperature) 33.507 0.05 "C (the C# sim: 33.507)")))
