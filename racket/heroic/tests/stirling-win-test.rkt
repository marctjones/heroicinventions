#lang racket/base
;; Issue #232: a second route wins by trace, the hot-air engine (game/routes/stirling.route names this test as its proof, #231). In the real
;; game (headless Godot, Jolt at 120 Hz) in lonely-rover-e2e, its 25 Wh found bank in the world's vault: #220's Stirling engine and ten
;; heliostats, built by the game's build steps; the engine joined by a shaft to the salvaged motor and the motor wired to the found bank by
;; the join step; and the call at the 03:00 pass on sol 3.
;;
;; The order, and why. The bank is -63 C at noon on sol 1 and passes 0 C in the night, after sunset, so the engine charges nothing on
;; sol 1. A paused sleep with the engine joined would hold the motor at a fixed rate whatever the sun (#269's part (b), parked by the
;; owner), so the engine is built at noon on sol 1 but joined only on sol 2's morning, while watched: built, then a paused sleep to 09:00
;; on sol 2 (the engine, unjoined, runs free under its drag and stops at night), then both joins, then a live sleep (the machines turning)
;; until the bank is full, then a paused sleep to the pass with a full bank, which a held motor cannot charge.
;;
;; Worked before running:
;;  - the vault, alone, with #232's lid fix (a shut lid blocks the mirror): the cells 13.3 C at 09:00 on sol 2, 34.5 C at 03:00 on sol 3
;;    (the rock peaks at 176.6 C on sol 2; before the fix it went to 762 C and the cells were 45.6 C, over the 45 C limit);
;;  - the engine at 09:00 on sol 2 makes about 162 W in its gas cycle (time-stepped from the dawn air, the template's 0.4375 of Carnot)
;;    and runs near its free speed, (P / k)^(1/3) = 227 rad/s; joined, it shares 0.5 x 227 / 0.596 = 190 rad/s with the rotor, over the
;;    157 rad/s cut-in at once; on the plain shaft it charges about 82 W at 09:00 rising to about 131 W by 10:00, so the 25 Wh (90 kJ)
;;    take about 900 s: full about 09:15 (78,600 s), between 78,000 and 79,500 s;
;;  - the call as the pass opens at 144,259.4 s, 03:00 on sol 3, not before; 25.000 Wh, all of it from the Stirling;
;;  - the routes (the links trace): the Stirling route started at the build (its engine and heat steps), wired and cut-in at the join,
;;    full at the fill; the windmill route never started (its windmill, gear-up, cut-in and wired steps stay -1; warm and full, the shared
;;    steps, carry their quiet times as for any route).
;; Measured (2026-12-08, on main 033ee7c with #280 landed): as worked. The charge climbs about 0.27 Wh in 10 s (about 98 W) to 24.73 Wh
;; at 78,630 s; full at 78,639.7 s (route.stirling.full); the call at 144,259.39 s, 03:00 on sol 3, the cells 34.47 C; the Stirling
;; route started at 3.1 s, heat at 3.1 s, cut-in and wired at 77,678.0 s; warm at 30,131 s; the windmill route never started.
;; A second run (R) builds e2e-route-test's windmill and joins it: the windmill route starts, and every Stirling step stays -1.
;; About 6 minutes, the two runs at once. Skipped when Godot is not installed.
(require rackunit racket/list racket/string racket/system racket/port racket/file racket/runtime-path
         (only-in heroic/godothost godot-available? godot-binary))

(define-runtime-path game-dir "../../../game")

(define (at frame key) (let ([p (assq key (cdr frame))]) (if p (cadr p) (error 'at "no field ~a at ~a s" key (car frame)))))
(define (first-frame run pred) (for/first ([f run] #:when (pred f)) f))

(define (run-game env-list)
  (define env (environment-variables-copy (current-environment-variables)))
  (environment-variables-set! env #"HEROIC_WORLD" #"lonely-rover-e2e")
  (for ([kv env-list]) (environment-variables-set! env (string->bytes/utf-8 (car kv)) (string->bytes/utf-8 (cdr kv))))
  (string-split
   (parameterize ([current-directory game-dir] [current-environment-variables env])
     (with-output-to-string (λ () (system* godot-binary "--headless" "--fixed-fps" "120" "--path" "."))))
   "\n"))

(define (trace-frames path) (if (file-exists? path) (call-with-input-file path (λ (in) (for/list ([f (in-port read in)]) f))) '()))

(define dir (make-temporary-file "stirling-win~a" 'directory))

(define sol 88775.0)
(define pass (+ sol (* 15 (/ sol 24))))   ; 03:00 on sol 3: 144,259.4 s after the noon start
(define join-at 77678)                    ; 09:00 on sol 2

(define stirling-build
  (string-join
   (append
    (list "build new 220 126"
          "build (post stand #:at (0 0 0) #:size-x 0.6 #:size-y 1.5 #:size-z 0.6)"
          "build (stirling eng #:at (0 1.5 0) #:aperture 1 #:conductance 14 #:load 0)")
    (for/list ([x '(-2.4 -1.2 0 1.2 2.4 -2.4 -1.2 0 1.2 2.4)] [i (in-naturals 1)])
      (format "build (mirror m~a #:at (~a ~a ~a) #:area 1 #:onto eng)" i x (if (<= i 5) 0.7 1.3) (if (<= i 5) -3.2 -4.7)))
    (list "build done"))
   "; "))

;; e2e-route-test's windmill: the post, the sails and four 72:18 stages (256:1)
(define (stage name-w name-p x z prev)
  (list (format "build (wheel ~a #:catalogue involute-gear-m5-72 #:at (~a 11 ~a))" name-w x z)
        (format "build (arbor ~a ~a)" prev name-w)
        (format "build (wheel ~a #:catalogue involute-gear-m5-18 #:at (~a 11 ~a))" name-p (+ x 0.225) z)
        (format "build (mesh ~a ~a)" name-w name-p)))
(define windmill-build
  (string-join
   (append '("build new 180 105" "build (post tower #:at (0.45 0 -1.45) #:size-y 10.6 #:size-x 0.6 #:size-z 0.6)" "build (windmill sails #:at (0 11 0))")
           (stage "wheel-a" "pinion-b" 0 -1.3 "sails") (stage "wheel-b" "pinion-c" 0.225 -1.4 "pinion-b")
           (stage "wheel-c" "pinion-d" 0.45 -1.5 "pinion-c") (stage "wheel-d" "pinion-e" 0.675 -1.6 "pinion-d")
           '("build done"))
   "; "))

(define (run name input seconds dt)
  (define trace (path->string (build-path dir name)))
  (define lines (run-game `(("HEROIC_INPUT" . ,input) ("HEROIC_QUIT_AFTER_SIM_SECONDS" . ,(number->string seconds))
                            ("HEROIC_TRACE" . ,trace) ("HEROIC_TRACE_DT" . ,(number->string dt)))))
  (define (t suffix) (trace-frames (string-append trace "." suffix)))
  (hash 'lines lines 'bank (t "battery-bank") 'motor (t "motors") 'links (t "links") 'engine (t "built-1")))

(when (godot-available?)
  (define plans
    (list (λ () (run "W" (string-append "wait 360; " stirling-build
                                        (format "; sleep until scene.elapsed above ~a limit 80000 paused; " join-at)
                                        "join built-1.eng motors.rotor; join motors.motor battery-bank.bank; "
                                        "sleep until bank.full above 0.5 limit 3600 live; "
                                        "sleep until bank.won above 0.5 limit 70000 paused; waitsim 30")
                     144400 10))
          (λ () (run "R" (string-append "wait 360; " windmill-build "; join built-1.pinion-e motors.rotor; join motors.motor battery-bank.bank; waitsim 60")
                     70 1))))
  (define results (make-vector 2 #f))
  (for-each thread-wait (for/list ([p plans] [i (in-naturals)]) (thread (λ () (vector-set! results i (p))))))
  (define-values (W R) (values (vector-ref results 0) (vector-ref results 1)))
  (define (has? rx r) (for/or ([l (hash-ref r 'lines)]) (regexp-match? rx l)))
  (define (last-links r) (last (hash-ref r 'links)))

  (test-case "the player builds the engine at noon on sol 1 and joins it to the found motor and the bank on sol 2's morning"
    (check-true (has? #rx"^\\[build\\] placed built-1 at \\(220.00 -[0-9.]+ 126.00\\)" W))
    (check-false (has? #rx"BuildMode\\] error" W))
    (check-false (has? #rx"\\[routes\\].*(error|no condition)" W) "the routes load")
    (check-true (has? #rx"^\\[links\\] joined: shaft shaft-1 from built-1.eng to motors.rotor$" W))
    (check-true (has? #rx"^\\[links\\] joined: wire wire-1 from motors.motor to battery-bank.bank$" W))
    (check-false (has? #rx"^join: " W)))

  (test-case "the bank fills on sol 2's morning sun, all of it from the Stirling, and the call goes out as the pass opens at 03:00 on sol 3"
    (define bank (hash-ref W 'bank))
    ;; the moment the bank goes full is the links trace's route.stirling.full (a bank-full condition, read every tick); the bank's own
    ;; trace has no frame there: the paused sleep to the pass starts as the bank fills and writes no frames, so its first 25 Wh frame is
    ;; the call's (measured 2026-12-08: the last frame before the sleep 24.73 Wh at 78,630 s, full at 78,639.7 s)
    (define full-at (at (last-links W) 'route.stirling.full))
    (define filling (filter (λ (f) (< (car f) full-at)) bank))
    (define won (first-frame bank (λ (f) (> (at f 'bank.won) 0.5))))
    (printf "STIRLING WIN: full at ~a s; the last frame before it ~a s at ~a Wh; the call at ~a s, sol ~a, ~a h, the cells ~a C\n"
            full-at (car (last filling)) (at (last filling) 'bank.charge) (car won) (at won 'scene.sol) (at won 'scene.time) (at won 'cells.temperature))
    (check-true (< 78000 full-at 79500) (format "full at ~a s (worked about 78,600: 09:15 on sol 2)" full-at))
    (check-true (< 24 (at (last filling) 'bank.charge) 25) "the charge climbs to full under the engine, not in a jump")
    (check-= (at won 'bank.charge) 25 1e-6 "Wh at the call")
    (check-true (<= pass (car won) (+ pass 11)) (format "the call at ~a s; the pass opens at ~a s" (car won) pass))
    (for ([f bank] #:when (< (car f) pass)) (check-= (at f 'bank.won) 0 0 (format "no call before the pass, at ~a s" (car f))))
    (check-= (at won 'scene.sol) 3 0)
    (check-true (<= 3.0 (at won 'scene.time) 3.01))
    (check-= (at won 'cells.temperature) 34.5 1 "C at the call (the vault alone: 34.5; under 45 since the shut lid blocks the mirror)")
    (check-true (has? #rx"win: The call went out from bank on sol 3 at 03:00" W))
    (check-true (has? #rx"^\\[frontend\\] ending source stirling: 25.000 Wh" W) "all of the charge from the Stirling")
    (check-true (has? #rx"^\\[frontend\\] ending: bank sol 3 at 03:00, 25.00 of 25.00 Wh at [0-9.]+ C, sources 1" W)))

  (test-case "the trace that follows the Stirling route reveals only its steps; the windmill route never starts"
    (define l (last-links W))
    (printf "STIRLING ROUTE: started ~a, engine ~a, heat ~a, wired ~a, cut-in ~a, warm ~a, full ~a, the call ~a; windmill started ~a\n"
            (at l 'route.stirling.started) (at l 'route.stirling.engine) (at l 'route.stirling.heat) (at l 'route.stirling.wired)
            (at l 'route.stirling.cut-in) (at l 'route.stirling.warm) (at l 'route.stirling.full) (at l 'route.final.the-call)
            (at l 'route.windmill.started))
    (check-true (< 0 (at l 'route.stirling.started) 30) "started at the build")
    (check-= (at l 'route.stirling.engine) (at l 'route.stirling.started) 1e-9)
    (check-true (<= 0 (at l 'route.stirling.heat) 30) "the mirrors light it as they are built")
    (check-true (<= join-at (at l 'route.stirling.wired) (+ join-at 20)) "wired at the join")
    (check-true (<= join-at (at l 'route.stirling.cut-in) (+ join-at 30)) "over the cut-in at once: the engine was turning")
    (check-true (< 0 (at l 'route.stirling.warm) join-at) "the bank warm in the night")
    (check-true (< 78000 (at l 'route.stirling.full) 79500))
    (check-true (<= pass (at l 'route.final.the-call) (+ pass 11)))
    (for ([step '(route.windmill.started route.windmill.windmill route.windmill.gear-up route.windmill.cut-in route.windmill.wired)])
      (check-= (at l step) -1 0 (format "~a never met" step)))
    (check-false (has? #rx"Route started: The windmiller" W))
    (check-true (has? #rx"Route started: The hot-air engineer" W)))

  (test-case "the trace that follows the windmill route reveals only its steps; the Stirling route never starts"
    (define l (last-links R))
    (check-true (<= 0 (at l 'route.windmill.started)) "the windmill route started")
    (for ([step '(route.windmill.windmill route.windmill.gear-up route.windmill.wired)])
      (check-true (<= 0 (at l step)) (format "~a met" step)))
    (for ([step '(route.stirling.started route.stirling.engine route.stirling.heat route.stirling.cut-in route.stirling.wired)])
      (check-= (at l step) -1 0 (format "~a never met" step)))
    (check-false (has? #rx"Route started: The hot-air engineer" R))))
