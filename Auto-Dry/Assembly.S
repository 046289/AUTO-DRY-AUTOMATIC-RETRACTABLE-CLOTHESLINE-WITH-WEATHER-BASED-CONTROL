
; =========================================================
; AUTO-DRY
; Arduino Nano ATmega328P - AVR Assembly only
;
; D2  / PD2 = IR Sensor
; D3  / PD3 = Rain Sensor (ACTIVE LOW)
; D4  / PD4 = System ON/OFF Button
; D5  / PD5 = DAY/NIGHT Mode Button
; D7  / PD7 = Warning LED
; D8  / PB0 = Active Buzzer
; D9  / PB1 = Servo Signal
; D11 / PB3 = DAY Indicator LED
; D12 / PB4 = NIGHT Indicator LED
;
; BUTTONS:
; HIGH = Pressed
; LOW  = Released
;
; IR SENSOR:
; D2 LOW  = Detected
; D2 HIGH = Not detected
;
; RAIN SENSOR:
; D3 LOW  = Rain detected
; D3 HIGH = No rain
;
; SERVO:
; r20 = 13 -> RETRACT
; r20 = 37 -> EXTEND
;
; SYSTEM:
; r18 = 0 -> OFF (DEFAULT)
; r18 = 1 -> ON
;
; MODE:
; r25 = 0 -> DAY
; r25 = 1 -> NIGHT
;
; RAIN STATES:
; r19 = 0 -> Normal operation
; r19 = 1 -> Rain detection countdown
; r19 = 2 -> Rain confirmed
; r19 = 3 -> Rain clear countdown
;
; PRIORITY:
; 1. System OFF -> RETRACT
; 2. Confirmed rain -> RETRACT
; 3. Rain clear countdown -> RETRACT
; 4. NIGHT mode -> EXTEND
; 5. DAY mode -> Check IR
;
; =========================================================

.global setup
.global loop

.text


; =========================================================
; SETUP
; =========================================================

setup:

    clr r1

    ; D7 WARNING LED OUTPUT
    sbi 0x0A, 7

    ; D8 BUZZER OUTPUT
    sbi 0x04, 0

    ; D9 SERVO OUTPUT
    sbi 0x04, 1

    ; D11 DAY LED OUTPUT
    sbi 0x04, 3

    ; D12 NIGHT LED OUTPUT
    sbi 0x04, 4

    ; D2 IR SENSOR INPUT
    cbi 0x0A, 2
    cbi 0x0B, 2

    ; D3 RAIN SENSOR INPUT
    cbi 0x0A, 3
    cbi 0x0B, 3

    ; D4 SYSTEM BUTTON INPUT
    cbi 0x0A, 4
    cbi 0x0B, 4

    ; D5 MODE BUTTON INPUT
    cbi 0x0A, 5
    cbi 0x0B, 5

    ; WARNING LED OFF
    cbi 0x0B, 7

    ; BUZZER OFF
    cbi 0x05, 0

    ; SERVO SIGNAL LOW
    cbi 0x05, 1

    ; SYSTEM DEFAULT OFF
    clr r18

    ; DEFAULT DAY MODE
    clr r25

    ; INITIAL SERVO POSITION = RETRACT
    ldi r20, 13
    clr r27

    ; SERVO MOVEMENT DIVIDER
    clr r24

    ; RAIN STATE = NORMAL
    clr r19

    ; RAIN TIMER COUNTERS
    clr r30
    clr r31

    ; UPDATE MODE LEDS
    rcall update_mode_leds

    ret


; =========================================================
; MAIN LOOP
; =========================================================

loop:

main_loop:


    ; -----------------------------------------------------
    ; BUTTON 1: SYSTEM ON/OFF - D4
    ; -----------------------------------------------------

    sbis 0x09, 4
    rjmp check_mode_button

    rcall delay_10ms
    rcall delay_10ms

    sbis 0x09, 4
    rjmp check_mode_button

    ; TOGGLE SYSTEM
    ldi r26, 1
    eor r18, r26

    ; UPDATE MODE LEDS
    rcall update_mode_leds


button1_wait_release:

    sbis 0x09, 4
    rjmp button1_released

    rcall delay_10ms
    rjmp button1_wait_release


button1_released:


    ; -----------------------------------------------------
    ; BUTTON 2: DAY/NIGHT MODE - D5
    ; -----------------------------------------------------

check_mode_button:

    ; SYSTEM OFF = IGNORE MODE BUTTON
    tst r18
    breq update_rain_state

    sbis 0x09, 5
    rjmp update_rain_state

    rcall delay_10ms
    rcall delay_10ms

    sbis 0x09, 5
    rjmp update_rain_state

    ; TOGGLE DAY/NIGHT
    ldi r26, 1
    eor r25, r26

    rcall update_mode_leds


button2_wait_release:

    sbis 0x09, 5
    rjmp button2_released

    rcall delay_10ms
    rjmp button2_wait_release


button2_released:


; =========================================================
; UPDATE RAIN SENSOR STATE
;
; D3 LOW  = RAIN DETECTED
; D3 HIGH = NO RAIN
; =========================================================

update_rain_state:

    cpi r19, 0
    breq rain_wait_for_detection

    cpi r19, 1
    breq rain_detection_timer

    cpi r19, 2
    breq rain_wait_for_clear

    rjmp rain_clear_timer


; =========================================================
; STATE 0: WAIT FOR RAIN DETECTION
; D3 LOW = RAIN DETECTED
; =========================================================

rain_wait_for_detection:

    ; D3 HIGH = NO RAIN
    sbic 0x09, 3
    rjmp calculate_target

    ; D3 LOW = RAIN DETECTED
    ; START DETECTION COUNTDOWN
    ldi r19, 1
    clr r30
    clr r31

    rjmp calculate_target


; =========================================================
; STATE 1: RAIN DETECTION COUNTDOWN
;
; D3 MUST REMAIN LOW
; IF D3 BECOMES HIGH, CANCEL COUNTDOWN
; =========================================================

rain_detection_timer:

    ; D3 HIGH = RAIN DISAPPEARED
    sbic 0x09, 3
    rjmp rain_detection_cancelled

    ; D3 LOW = RAIN STILL DETECTED
    inc r30
    brne rain_detection_compare

    inc r31


rain_detection_compare:

    ; CHECK 500 COUNTS = 0x01F4

    cpi r31, 1
    brlo rain_detection_wait

    brne rain_detection_confirmed

    cpi r30, 129
    brlo rain_detection_wait


rain_detection_confirmed:

    ; RAIN DETECTED FOR REQUIRED DURATION
    ; MOVE TO CONFIRMED RAIN STATE

    ldi r19, 2

    clr r30
    clr r31

    rjmp calculate_target


rain_detection_cancelled:

    ; RAIN DISAPPEARED BEFORE COUNTDOWN FINISHED
    ; CANCEL AND RESET EVERYTHING

    clr r19
    clr r30
    clr r31

    rjmp calculate_target


rain_detection_wait:

    rjmp calculate_target


; =========================================================
; STATE 2: RAIN CONFIRMED
;
; KEEP SERVO RETRACTED
; WAIT UNTIL RAIN STOPS
; =========================================================

rain_wait_for_clear:

    ; D3 LOW = RAIN STILL DETECTED
    sbic 0x09, 3
    rjmp rain_start_clear_timer

    rjmp calculate_target


rain_start_clear_timer:

    ; D3 HIGH = NO RAIN
    ; START CLEAR COUNTDOWN

    ldi r19, 3

    clr r30
    clr r31

    rjmp calculate_target


; =========================================================
; STATE 3: RAIN CLEAR COUNTDOWN
;
; D3 MUST REMAIN HIGH
; IF D3 BECOMES LOW, RESET CLEAR COUNTDOWN
; =========================================================

rain_clear_timer:

    ; D3 LOW = RAIN RETURNED
    sbis 0x09, 3
    rjmp rain_clear_rain_returned

    ; D3 HIGH = STILL NO RAIN
    inc r30
    brne rain_clear_compare

    inc r31


rain_clear_compare:

    ; CHECK 500 COUNTS = 0x01F4

    cpi r31, 1
    brlo rain_clear_wait

    brne rain_clear_finished

    cpi r30, 129
    brlo rain_clear_wait


rain_clear_finished:

    ; RAIN HAS REMAINED CLEAR
    ; RETURN TO NORMAL OPERATION

    clr r19
    clr r30
    clr r31

    rjmp calculate_target


rain_clear_rain_returned:

    ; RAIN DETECTED AGAIN
    ; CANCEL CLEAR COUNTDOWN
    ; RETURN TO CONFIRMED RAIN STATE

    ldi r19, 2

    clr r30
    clr r31

    rjmp calculate_target


rain_clear_wait:

    rjmp calculate_target


; =========================================================
; DETERMINE SERVO TARGET
; =========================================================

calculate_target:

    ; SYSTEM OFF = RETRACT
    ; DO NOT CHECK IR SENSOR

    tst r18
    breq target_retract

    ; CONFIRMED RAIN = RETRACT

    cpi r19, 2
    breq target_retract

    ; WAITING FOR RAIN CLEAR = RETRACT

    cpi r19, 3
    breq target_retract

    ; NIGHT MODE = EXTEND

    tst r25
    brne target_extend

    ; DAY MODE = CHECK IR SENSOR
    ; D2 LOW = DETECTED = EXTEND
    ; D2 HIGH = NOT DETECTED = RETRACT

    sbis 0x09, 2
    rjmp target_extend

    rjmp target_retract


target_retract:

    clr r27
    rjmp run_servo


target_extend:

    ldi r27, 1


run_servo:

    ; UPDATE SERVO
    rcall servo_frame

    rcall delay_10ms

    rjmp main_loop


; =========================================================
; UPDATE MODE INDICATOR LEDS
; =========================================================

update_mode_leds:

    ; SYSTEM OFF = BOTH OFF

    tst r18
    breq mode_leds_off

    ; CHECK MODE

    tst r25
    brne mode_leds_night


mode_leds_day:

    ; DAY ON, NIGHT OFF

    sbi 0x05, 3
    cbi 0x05, 4

    ret


mode_leds_night:

    ; DAY OFF, NIGHT ON

    cbi 0x05, 3
    sbi 0x05, 4

    ret


mode_leds_off:

    ; BOTH OFF

    cbi 0x05, 3
    cbi 0x05, 4

    ret


; =========================================================
; SERVO CONTROL
; =========================================================

servo_frame:

    ; SELECT TARGET PULSE VALUE

    tst r27
    breq servo_target_retract

    ; EXTEND = 90 DEGREES

    ldi r26, 37

    rjmp servo_compare_target


servo_target_retract:

    ; RETRACT = 0 DEGREES

    ldi r26, 13


servo_compare_target:

    cp r20, r26
    breq servo_at_target

    ; SERVO IS MOVING
    ; WARNING LED AND BUZZER ON

    sbi 0x0B, 7
    sbi 0x05, 0

    ; MOVE EVERY OTHER FRAME

    ldi r26, 1
    eor r24, r26

    tst r24
    brne servo_output_pulse

    ; SELECT MOVEMENT DIRECTION

    tst r27
    breq servo_move_retract

    ; MOVE TOWARD EXTEND

    inc r20

    rjmp servo_output_pulse


servo_move_retract:

    ; MOVE TOWARD RETRACT

    dec r20

    rjmp servo_output_pulse


servo_at_target:

    ; SERVO REACHED TARGET
    ; WARNING LED AND BUZZER OFF

    cbi 0x0B, 7
    cbi 0x05, 0

    clr r24


; =========================================================
; SERVO SIGNAL ON D9 / PB1
; =========================================================

servo_output_pulse:

    ; SIGNAL HIGH

    sbi 0x05, 1

    mov r22, r20


servo_pulse_high_outer:

    ldi r23, 250


servo_pulse_high_inner:

    dec r23
    brne servo_pulse_high_inner

    dec r22
    brne servo_pulse_high_outer

    ; SIGNAL LOW

    cbi 0x05, 1

    ; LOW INTERVAL

    ldi r21, 2


servo_pulse_low_outer:

    ldi r22, 253


servo_pulse_low_middle:

    ldi r23, 200


servo_pulse_low_inner:

    dec r23
    brne servo_pulse_low_inner

    dec r22
    brne servo_pulse_low_middle

    dec r21
    brne servo_pulse_low_outer

    ret


; =========================================================
; APPROXIMATE 10 ms DELAY
; =========================================================

delay_10ms:

    ldi r22, 160


delay_outer:

    ldi r23, 250


delay_inner:

    dec r23
    brne delay_inner

    dec r22
    brne delay_outer

    ret
