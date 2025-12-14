module clock_top(
    input clk_1k,
    input rst,

    // 시/분 조정 버튼
    input btn_time_c,
    input btn_minute_c,
    input btn_up,
    input btn_down,
    input btn_home,

    // 세계시간 조정 모드 진입 버튼
    input btn_world_mode,

    // 스톱워치 모드 진입 버튼
    input btn_stop,

    // === 타이머 관련 버튼 ===
    input btn_timer_mode,      // 타이머 모드 진입
    input btn_timer_min_up,    // 타이머 분 +1
    input btn_timer_min_down,  // 타이머 분 -1

    // === 알람 모드 버튼 ===
    input btn_alarm_mode,      // 알람 모드 진입

    // 12/24 모드 스위치 (0=24H, 1=12H)
    input sw_12h,

    // 7-Segment (8자리)
    output [7:0] seg_com,
    output [7:0] seg_data,

    // PIEZO & LED (타이머/알람 공용 알람용)
    output piezo_out,
    output [7:0] led_out,

    // === Text LCD 실제 핀 ===
    output LCD_RS,
    output LCD_RW,
    output LCD_E,
    output [7:0] LCD_DATA
);

    // 1) 모드 정의 (기본 시계 내부 세부 모드)
    localparam MODE_CLOCK      = 2'd0;
    localparam MODE_SET_H      = 2'd1;
    localparam MODE_SET_M      = 2'd2;
    localparam MODE_WORLD_TIME = 2'd3;

    reg [1:0] mode, next_mode;

    // 스톱워치 / 타이머 / 알람 모드 플래그
    reg is_stopwatch; // 0: 시계/타이머/알람, 1: 스톱워치 모드
    reg is_timer;     // 0: 시계/스톱워치/알람, 1: 타이머 모드
    reg is_alarm;     // 0: 시계/스톱워치/타이머, 1: 알람 모드

    // 타이머 알람 상태 (소리 + LED, 타이머 전용)
    reg timer_alarm_active;

    // 알람 시간 및 상태
    reg [4:0] alarm_hour;   // 0~23
    reg [5:0] alarm_min;    // 0~59
    reg       alarm_enable; // 알람 ON/OFF
    reg       alarm_ring;   // 실제 알람이 울리는 중인지

    // 타이머/알람 공용 알람 신호
    wire alarm_active = timer_alarm_active || alarm_ring;

    // 2) 버튼 edge detect
    reg  b0,b1,b2,b3,b4,b5,b6,b7,b8,b9,b10;
    wire p_time_c, p_minute_c, p_up, p_down, p_home;
    wire p_world_mode, p_stop;
    wire p_timer_mode, p_timer_min_up, p_timer_min_down;
    wire p_alarm_mode;

    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            b0<=0; b1<=0; b2<=0; b3<=0; b4<=0;
            b5<=0; b6<=0; b7<=0; b8<=0; b9<=0; b10<=0;
        end else begin
            b0  <= btn_time_c;
            b1  <= btn_minute_c;
            b2  <= btn_up;
            b3  <= btn_down;
            b4  <= btn_home;
            b5  <= btn_world_mode;
            b6  <= btn_stop;
            b7  <= btn_timer_mode;
            b8  <= btn_timer_min_up;
            b9  <= btn_timer_min_down;
            b10 <= btn_alarm_mode;
        end
    end

    assign p_time_c         = btn_time_c         & ~b0;
    assign p_minute_c       = btn_minute_c       & ~b1;
    assign p_up             = btn_up             & ~b2;
    assign p_down           = btn_down           & ~b3;
    assign p_home           = btn_home           & ~b4;
    assign p_world_mode     = btn_world_mode     & ~b5;
    assign p_stop           = btn_stop           & ~b6;
    assign p_timer_mode     = btn_timer_mode     & ~b7;
    assign p_timer_min_up   = btn_timer_min_up   & ~b8;
    assign p_timer_min_down = btn_timer_min_down & ~b9;
    assign p_alarm_mode     = btn_alarm_mode     & ~b10;

    // 3) 기본 시계 내부 모드 FSM (시/분 조정, 세계시간)
    always @(*) begin
        next_mode = mode;

        if (p_home && !is_timer && !is_stopwatch && !is_alarm) begin
            // 일반 시계 모드에서 home: 항상 CLOCK으로
            next_mode = MODE_CLOCK;
        end else if (!is_timer && !is_stopwatch && !is_alarm) begin
            case (mode)
                MODE_CLOCK: begin
                    if      (p_time_c)     next_mode = MODE_SET_H;
                    else if (p_minute_c)   next_mode = MODE_SET_M;
                    else if (p_world_mode) next_mode = MODE_WORLD_TIME;
                end
                MODE_SET_H: ;
                MODE_SET_M: ;
                MODE_WORLD_TIME: ;
            endcase
        end
    end

    always @(posedge clk_1k or posedge rst) begin
        if (rst)
            mode <= MODE_CLOCK;
        else
            mode <= next_mode;
    end

    // 3-1) 스톱워치 모드 플래그
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            is_stopwatch <= 1'b0;
        end else begin
            if (p_stop) begin
                is_stopwatch <= 1'b1;   // 스톱워치 모드 진입
            end else if (p_home || p_timer_mode || p_alarm_mode) begin
                is_stopwatch <= 1'b0;   // home/타이머/알람 진입 시 스톱워치 화면 종료
            end
        end
    end

    // 3-2) 타이머 모드 플래그
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            is_timer <= 1'b0;
        end else begin
            if (p_timer_mode) begin
                is_timer <= 1'b1;   // 타이머 모드 진입
            end else if ((p_home && is_timer && !alarm_active) || p_alarm_mode) begin
                // 알람이 이미 꺼진 상태에서 home → 타이머 모드 종료
                // 또는 알람 모드 진입 시 타이머 모드 종료
                is_timer <= 1'b0;
            end
            // 알람 활성 중 p_home 은 timer_alarm_active 블록에서 처리, is_timer 는 유지
        end
    end

    // 3-3) 알람 모드 플래그
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            is_alarm <= 1'b0;
        end else begin
            if (p_alarm_mode) begin
                is_alarm <= 1'b1;   // 알람 모드 진입 (이제 여기서는 값 초기화 안 함)
            end else if (p_home && is_alarm && !alarm_active) begin
                // 알람이 울리지 않을 때 home → 알람 모드 종료
                is_alarm <= 1'b0;
            end
            // 알람 울리는 중 home 은 alarm 제어 블록에서 우선 처리
        end
    end

    // 4) 시/분 조정용 up/down (시계 모드에서만 의미 있음)
    wire hour_up   = (mode == MODE_SET_H) && p_up   && !is_stopwatch && !is_timer && !is_alarm;
    wire hour_down = (mode == MODE_SET_H) && p_down && !is_stopwatch && !is_timer && !is_alarm;

    wire min_up    = (mode == MODE_SET_M) && p_up   && !is_stopwatch && !is_timer && !is_alarm;
    wire min_down  = (mode == MODE_SET_M) && p_down && !is_stopwatch && !is_timer && !is_alarm;

    // 5) 세계시간 state (시계 모드에서만 변경)
    reg [2:0] world_state;

    always @(posedge clk_1k or posedge rst) begin
        if (rst)
            world_state <= 3'd0;
        else if (!is_stopwatch && !is_timer && !is_alarm &&
                 (mode == MODE_WORLD_TIME) && p_up) begin
            if (world_state == 3'd5)
                world_state <= 3'd0;
            else
                world_state <= world_state + 3'd1;
        end
    end

    integer offset;
    always @(*) begin
        case(world_state)
            3'd0: offset =   0;  // 서울
            3'd1: offset =  -1;  // 베이징
            3'd2: offset = -14;  // 뉴욕
            3'd3: offset =  -9;  // 런던
            3'd4: offset =  -5;  // 두바이
            3'd5: offset =   2;  // 시드니
            default: offset = 0;
        endcase
    end

    // 6) time_core_v2 (기본 시계용)
    wire [3:0] h_ten, h_one;
    wire [3:0] m_ten, m_one;
    wire [3:0] s_ten, s_one;

    time_core_v2 core (
        .clk_1k   (clk_1k),
        .rst      (rst),
        .hour_up  (hour_up),
        .hour_down(hour_down),
        .min_up   (min_up),
        .min_down (min_down),
        .h_ten(h_ten), .h_one(h_one),
        .m_ten(m_ten), .m_one(m_one),
        .s_ten(s_ten), .s_one(s_one)
    );

    // 6-1) 스톱워치용 카운터 sw_core
    wire [3:0] sw_h_ten, sw_h_one;
    wire [3:0] sw_m_ten, sw_m_one;
    wire [3:0] sw_s_ten, sw_s_one;

    reg sw_run;
    reg sw_clear;

    sw_core u_sw_core (
        .clk_1k   (clk_1k),
        .rst      (rst),
        .sw_run   (sw_run),
        .sw_clear (sw_clear),
        .sw_h_ten (sw_h_ten), .sw_h_one(sw_h_one),
        .sw_m_ten (sw_m_ten), .sw_m_one(sw_m_one),
        .sw_s_ten (sw_s_ten), .sw_s_one(sw_s_one)
    );

    // 스톱워치 RUN/STOP 제어
    // - 스톱워치 모드(is_stopwatch=1)에서만 up/down 으로 변경
    // - 모드 밖에 나가도 sw_run 상태는 그대로 유지 → 백그라운드 동작
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            sw_run <= 1'b0;
        end else begin
            if (is_stopwatch) begin
                if (p_up)
                    sw_run <= 1'b1;  // 스톱워치 시작/재시작
                else if (p_down)
                    sw_run <= 1'b0;  // 스톱워치 정지
            end
            // is_stopwatch=0 일 때는 sw_run 유지
        end
    end

    // 스톱워치 clear
    // - 리셋 시: 1 → 00:00:00
    // - 스톱워치 모드에서 "멈춰 있는 상태(sw_run=0)"로 home 으로 나갈 때만 1 펄스
    //   → 실행 중일 때는 home 으로 나가도 값 유지
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            sw_clear <= 1'b1;
        end else begin
            sw_clear <= 1'b0;  // 기본 0

            if (p_home && is_stopwatch && !sw_run)
                sw_clear <= 1'b1;
        end
    end

    // 6-2) 타이머용 카운터 timer_core
    wire [3:0] t_h_ten, t_h_one;
    wire [3:0] t_m_ten, t_m_one;
    wire [3:0] t_s_ten, t_s_one;
    wire       t_is_zero;
    wire       t_done;      // timer_core에서 나오는 done(=t_is_zero)

    reg t_run;
    reg t_clear;

    // 타이머 시간/분 설정용 신호
    wire t_hour_up   = is_timer && p_time_c;        // 타이머 모드에서 시간 +1
    wire t_hour_down = is_timer && p_minute_c;      // 타이머 모드에서 시간 -1
    wire t_min_up    = is_timer && p_timer_min_up;  // 타이머 모드에서 분 +1
    wire t_min_down  = is_timer && p_timer_min_down;// 타이머 모드에서 분 -1

    // 타이머 RUN 제어
    // - 타이머 모드(is_timer=1)에서만 up/down 으로 변경
    // - 모드 밖에 나가도 t_run 상태는 유지 → 백그라운드에서 카운트다운
    // - 타이머 알람 울리는 상태에서 home 누르면 t_run 도 0으로 내려서 T 아이콘 제거
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            t_run <= 1'b0;
        end else begin
            if (is_timer) begin
                if (p_up)
                    t_run <= 1'b1;  // 타이머 시작/재시작
                else if (p_down)
                    t_run <= 1'b0;  // 타이머 정지
            end else if (timer_alarm_active && p_home) begin
                // 알람이 울리는 중에 home 을 누른 경우
                // 실행 플래그도 같이 내려서 시계 모드에서 T 표시가 사라지도록 함
                t_run <= 1'b0;
            end
        end
    end

    // 타이머 clear
    // - 리셋 시: 1 → 00:00:00
    // - "타이머 모드 + 멈춘 상태(t_run=0) + 알람 비활성 + home" 로 나갈 때만 초기화
    //   → 실행 중에 나가면 값 유지
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            t_clear <= 1'b1;
        end else begin
            t_clear <= 1'b0;  // 기본 0

            if (p_home && is_timer && !alarm_active && !t_run)
                t_clear <= 1'b1;
        end
    end

    timer_core u_timer_core (
        .clk_1k    (clk_1k),
        .rst       (rst),
        .t_hour_up (t_hour_up),
        .t_hour_down(t_hour_down),
        .t_min_up  (t_min_up),
        .t_min_down(t_min_down),
        .t_run     (t_run),
        .t_clear   (t_clear),
        .t_h_ten   (t_h_ten), .t_h_one(t_h_one),
        .t_m_ten   (t_m_ten), .t_m_one(t_m_one),
        .t_s_ten   (t_s_ten), .t_s_one(t_s_one),
        .t_is_zero (t_is_zero),
        .t_done    (t_done)
    );

    // 6-3) 타이머 알람 상태 관리 (소리 + LED)
    //      - 타이머는 모드와 상관없이 0에 도달하면 알람 ON
        reg t_is_zero_d;     // 이전 클럭에서의 t_is_zero
    reg timer_started;   // 한번이라도 non-zero 상태에서 t_run=1이었던 적이 있는지
    reg [13:0] timer_alarm_cnt; // 타이머 알람 지속 시간 (최대 9000ms 이상)

    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            t_is_zero_d    <= 1'b1;
            timer_started  <= 1'b0;
        end else begin
            t_is_zero_d <= t_is_zero;

            // clear 되면 "아직 시작 안 함" 상태로 리셋
            if (t_clear) begin
                timer_started <= 1'b0;
            end else begin
                // 타이머가 0이 아닌 값이고, 실제로 run 중이면 시작한 것으로 간주
                if (!t_is_zero && t_run)
                    timer_started <= 1'b1;
            end
        end
    end

    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            timer_alarm_active <= 1'b0;
            timer_alarm_cnt    <= 14'd0;
        end else begin
            // 타이머가 non-zero 상태에서 카운트다운 후, 0으로 "도달"한 순간만 알람 ON
            // (이제 is_timer 여부와 상관없이 동작)
            if (timer_started &&
                (t_is_zero == 1'b1) && (t_is_zero_d == 1'b0)) begin
                timer_alarm_active <= 1'b1;
                timer_alarm_cnt    <= 14'd0;   // 알람 시작 시점에서 0으로
            end else if (timer_alarm_active) begin
                // 알람 중: home 1번 → 타이머 알람만 OFF
                if (p_home) begin
                    timer_alarm_active <= 1'b0;
                    timer_alarm_cnt    <= 14'd0;
                end
                // 자동 종료: 9초(=9000ms) 지나면 OFF
                else if (timer_alarm_cnt == 14'd8999) begin
                    timer_alarm_active <= 1'b0;
                    timer_alarm_cnt    <= 14'd0;
                end else begin
                    timer_alarm_cnt    <= timer_alarm_cnt + 14'd1;
                end
            end else begin
                // 알람이 꺼져 있을 때는 카운터도 리셋
                timer_alarm_cnt <= 14'd0;
            end
        end
    end

    // 7) 세계시간 반영 (시계용)
    wire [4:0] hour24 = h_ten * 5'd10 + h_one;

    integer tmp;
    integer world_hour24;

    always @(*) begin
        tmp = hour24 + offset;

        if (tmp < 0)
            world_hour24 = tmp + 24;
        else if (tmp >= 24)
            world_hour24 = tmp - 24;
        else
            world_hour24 = tmp;
    end

    // 현재 분/초 (정수형) - 알람 비교용
    wire [5:0] cur_min = m_ten * 6'd10 + m_one;
    wire [5:0] cur_sec = s_ten * 6'd10 + s_one;

    // 7-1) 알람 시간 설정 및 알람 울림 제어
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            alarm_hour   <= 5'd0;
            alarm_min    <= 6'd0;
            alarm_enable <= 1'b0;
            alarm_ring   <= 1'b0;
        end else begin
            // 알람 모드에서만 시/분 조정 + ON/OFF
            if (is_alarm) begin
                // 시(hour) +1   (btn_time_c)
                if (p_time_c) begin
                    if (alarm_hour == 5'd23)
                        alarm_hour <= 5'd0;
                    else
                        alarm_hour <= alarm_hour + 5'd1;
                end

                // 시(hour) -1   (btn_minute_c)
                if (p_minute_c) begin
                    if (alarm_hour == 5'd0)
                        alarm_hour <= 5'd23;
                    else
                        alarm_hour <= alarm_hour - 5'd1;
                end

                // 분(min) +1    (btn_timer_min_up)
                if (p_timer_min_up) begin
                    if (alarm_min == 6'd59)
                        alarm_min <= 6'd0;
                    else
                        alarm_min <= alarm_min + 6'd1;
                end

                // 분(min) -1    (btn_timer_min_down)
                if (p_timer_min_down) begin
                    if (alarm_min == 6'd0)
                        alarm_min <= 6'd59;
                    else
                        alarm_min <= alarm_min - 6'd1;
                end

                // up: 알람 ON (설정 완료)
                if (p_up) begin
                    alarm_enable <= 1'b1;
                end

                // down: 알람 시간 00:00 + 알람 OFF
                if (p_down) begin
                    alarm_hour   <= 5'd0;
                    alarm_min    <= 6'd0;
                    alarm_enable <= 1'b0;
                    alarm_ring   <= 1'b0;
                end
            end

            // === 울림 조건 (모드와 상관없이 동작) ===
            if (alarm_enable &&
                !alarm_ring &&
                (world_hour24 == alarm_hour) &&
                (cur_min == alarm_min) &&
                (cur_sec == 6'd0)) begin
                alarm_ring <= 1'b1;
            end

            // home 버튼: 알람 울리는 중이면 끄면서 설정도 초기화
            //  → 알람이 한 번 울린 뒤 home 으로 끄고 다시 알람 모드 들어오면 00:00 표시
            if (p_home && alarm_ring) begin
                alarm_ring   <= 1'b0;
                alarm_hour   <= 5'd0;
                alarm_min    <= 6'd0;
                alarm_enable <= 1'b0;
            end

            // 알람 자체를 끄면 울림도 같이 OFF
            if (!alarm_enable) begin
                alarm_ring <= 1'b0;
            end
        end
    end

    // 8) 12/24 변환 (시계용)
    reg [4:0] hour12;
    reg       is_pm;

    always @(*) begin
        if (!sw_12h) begin
            hour12 = world_hour24;
            is_pm  = 1'b0;
        end else begin
            if (world_hour24 == 0) begin
                hour12 = 5'd12; is_pm = 1'b0;
            end else if (world_hour24 < 12) begin
                hour12 = world_hour24; is_pm = 1'b0;
            end else if (world_hour24 == 12) begin
                hour12 = 5'd12; is_pm = 1'b1;
            end else begin
                hour12 = world_hour24 - 12; is_pm = 1'b1;
            end
        end
    end

    wire [3:0] disp_h_ten = hour12 / 10;
    wire [3:0] disp_h_one = hour12 % 10;

    // 8-1) 표시용 숫자 선택 (시계 vs 스톱워치 vs 타이머)
    reg [3:0] show_h_ten, show_h_one;
    reg [3:0] show_m_ten, show_m_one;
    reg [3:0] show_s_ten, show_s_one;

    always @(*) begin
        if (is_timer) begin
            // 타이머 모드: 타이머 시간 표시
            show_h_ten = t_h_ten;
            show_h_one = t_h_one;
            show_m_ten = t_m_ten;
            show_m_one = t_m_one;
            show_s_ten = t_s_ten;
            show_s_one = t_s_one;
        end else if (is_stopwatch) begin
            // 스톱워치 모드
            show_h_ten = sw_h_ten;
            show_h_one = sw_h_one;
            show_m_ten = sw_m_ten;
            show_m_one = sw_m_one;
            show_s_ten = sw_s_ten;
            show_s_one = sw_s_one;
        end else begin
            // 시계 모드 + 알람 모드 모두 시계 시간 표시
            show_h_ten = disp_h_ten;
            show_h_one = disp_h_one;
            show_m_ten = m_ten;
            show_m_one = m_one;
            show_s_ten = s_ten;
            show_s_one = s_one;
        end
    end

    // 9) 7-segment 8자리 : HHMMSS__ (마지막 두 자리는 공백)
    seg8_driver seg_drv (
        .clk_1k (clk_1k),
        .rst    (rst),
        .d7     (show_h_ten),
        .d6     (show_h_one),
        .d5     (show_m_ten),
        .d4     (show_m_one),
        .d3     (show_s_ten),
        .d2     (show_s_one),
        .d1     (4'hF),   // 공백
        .d0     (4'hF),   // 공백
        .seg_com(seg_com),
        .seg_data(seg_data)
    );

    // 9-1) 타이머/알람 PIEZO & LED 패턴
    // 알람 LED 패턴용 (0.5초 단위로 앞/뒤 4개 번갈아)
    reg [9:0] alarm_led_cnt;   // 0~499 (500ms)
    reg       alarm_led_half;  // 0: 앞 4개, 1: 뒤 4개

    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            alarm_led_cnt  <= 10'd0;
            alarm_led_half <= 1'b0;
        end else if (alarm_ring) begin
            if (alarm_led_cnt == 10'd499) begin
                alarm_led_cnt  <= 10'd0;
                alarm_led_half <= ~alarm_led_half;
            end else begin
                alarm_led_cnt <= alarm_led_cnt + 10'd1;
            end
        end else begin
            alarm_led_cnt  <= 10'd0;
            alarm_led_half <= 1'b0;
        end
    end

    // 알람 piezo 패턴용 (800ms 주기)
    reg [9:0] alarm_pz_cnt;  // 0~799

    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            alarm_pz_cnt <= 10'd0;
        end else if (alarm_ring) begin
            if (alarm_pz_cnt == 10'd799)
                alarm_pz_cnt <= 10'd0;
            else
                alarm_pz_cnt <= alarm_pz_cnt + 10'd1;
        end else begin
            alarm_pz_cnt <= 10'd0;
        end
    end

    // 타이머 LED 패턴: timer_alarm_cnt 기반 1초 ON/OFF, 마지막까지 5번 ON
    wire [7:0] led_timer_pattern = timer_alarm_active ?
                                   (
                                       (timer_alarm_cnt < 14'd1000) ? 8'hFF :
                                       (timer_alarm_cnt < 14'd2000) ? 8'h00 :
                                       (timer_alarm_cnt < 14'd3000) ? 8'hFF :
                                       (timer_alarm_cnt < 14'd4000) ? 8'h00 :
                                       (timer_alarm_cnt < 14'd5000) ? 8'hFF :
                                       (timer_alarm_cnt < 14'd6000) ? 8'h00 :
                                       (timer_alarm_cnt < 14'd7000) ? 8'hFF :
                                       (timer_alarm_cnt < 14'd8000) ? 8'h00 :
                                       (timer_alarm_cnt < 14'd9000) ? 8'hFF : 8'h00
                                   )
                                   : 8'h00;

    // 알람 LED 패턴: 앞 4개 ↔ 뒤 4개 0.5초씩
    wire [7:0] led_alarm_pattern = alarm_ring ?
                                   (alarm_led_half ? 8'b1111_0000 : 8'b0000_1111) :
                                   8'h00;

    // 최종 LED 출력
    assign led_out = led_timer_pattern | led_alarm_pattern;

    // 타이머 PIEZO 패턴: 1s ON/1s OFF × 4 + 마지막 1s ON (총 5번 울림)
    wire timer_piezo = timer_alarm_active &&
                       (
                           (timer_alarm_cnt < 14'd1000) ||
                           (timer_alarm_cnt >= 14'd2000 && timer_alarm_cnt < 14'd3000) ||
                           (timer_alarm_cnt >= 14'd4000 && timer_alarm_cnt < 14'd5000) ||
                           (timer_alarm_cnt >= 14'd6000 && timer_alarm_cnt < 14'd7000) ||
                           (timer_alarm_cnt >= 14'd8000 && timer_alarm_cnt < 14'd9000)
                       );

    // 알람 PIEZO 패턴: 0~99 / 200~299 ms 구간에서만 ON
    wire alarm_piezo = alarm_ring &&
                       (
                           (alarm_pz_cnt < 10'd100) ||
                           (alarm_pz_cnt >= 10'd200 && alarm_pz_cnt < 10'd300)
                       );

    wire piezo_beep = timer_piezo | alarm_piezo;

    // 실제 소리용 캐리어(약 500Hz) - piezo_beep 구간에서만 토글
    reg piezo_carrier;

    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            piezo_carrier <= 1'b0;
        end else if (piezo_beep) begin
            piezo_carrier <= ~piezo_carrier;  // 1kHz에서 토글 → 약 500Hz 사각파
        end else begin
            piezo_carrier <= 1'b0;
        end
    end

    assign piezo_out = piezo_carrier;

    // 10) LCD 문자열 생성
    // 시계 모드에서만 STA 표시 (백그라운드 상태)
    wire is_clock_mode = (!is_stopwatch && !is_timer && !is_alarm);

    wire show_S = is_clock_mode && sw_run;
    wire show_T = is_clock_mode && (t_run || timer_alarm_active);
    wire show_A = is_clock_mode && (alarm_enable || alarm_ring);

    wire [7:0] ch_num [0:9];
    assign ch_num[0] = "0";
    assign ch_num[1] = "1";
    assign ch_num[2] = "2";
    assign ch_num[3] = "3";
    assign ch_num[4] = "4";
    assign ch_num[5] = "5";
    assign ch_num[6] = "6";
    assign ch_num[7] = "7";
    assign ch_num[8] = "8";
    assign ch_num[9] = "9";

    // show_*를 ASCII로 변환
    wire [7:0] ch_h_ten = ch_num[show_h_ten];
    wire [7:0] ch_h_one = ch_num[show_h_one];
    wire [7:0] ch_m_ten = ch_num[show_m_ten];
    wire [7:0] ch_m_one = ch_num[show_m_one];
    wire [7:0] ch_s_ten = ch_num[show_s_ten];
    wire [7:0] ch_s_one = ch_num[show_s_one];

    // 알람 시간 BCD → ASCII
    wire [3:0] alarm_h_ten = alarm_hour / 10;
    wire [3:0] alarm_h_one = alarm_hour % 10;
    wire [3:0] alarm_m_ten = alarm_min  / 10;
    wire [3:0] alarm_m_one = alarm_min  % 10;

    wire [7:0] ch_alarm_h_ten = ch_num[alarm_h_ten];
    wire [7:0] ch_alarm_h_one = ch_num[alarm_h_one];
    wire [7:0] ch_alarm_m_ten = ch_num[alarm_m_ten];
    wire [7:0] ch_alarm_m_one = ch_num[alarm_m_one];

    wire [7:0] ch_colon = ":";
    wire [7:0] ch_space = " ";

    reg [7:0] l1[0:15];
    reg [7:0] l2[0:15];

    integer i;

    always @(*) begin
        for(i=0; i<16; i=i+1) begin
            l1[i]=ch_space;
            l2[i]=ch_space;
        end

        // ---- Line 1 ----
        if (is_alarm) begin
            // 알람 모드: 알람 설정 시간 HH:MM:00 표시
            l1[0]=ch_alarm_h_ten;
            l1[1]=ch_alarm_h_one;
            l1[2]=ch_colon;
            l1[3]=ch_alarm_m_ten;
            l1[4]=ch_alarm_m_one;
            l1[5]=ch_colon;
            l1[6]="0";
            l1[7]="0";
        end else begin
            // 일반/스톱워치/타이머: 현재 show_* 기반 HH:MM:SS
            l1[0]=ch_h_ten;
            l1[1]=ch_h_one;
            l1[2]=ch_colon;
            l1[3]=ch_m_ten;
            l1[4]=ch_m_one;
            l1[5]=ch_colon;
            l1[6]=ch_s_ten;
            l1[7]=ch_s_one;
        end

        if (!sw_12h) begin
            l1[9]="2"; l1[10]="4"; l1[11]="H";
        end else begin
            l1[9]=is_pm?"P":"A";
            l1[10]="M";
        end

        // 12/24 표시 (위에서 이미 처리됨)
        // === STA 표시 (시계 모드에서만) ===
        if (is_clock_mode) begin
            l1[12] = " ";
            l1[13] = show_S ? "S" : " ";
            l1[14] = show_T ? "T" : " ";
            l1[15] = show_A ? "A" : " ";
        end
        // 시계 모드가 아니면 처음에 for문에서 이미 공백으로 초기화됨

        // ---- Line 2 : 도시 이름 (+ STOP / TIMER / ALARM) ----
        if (is_alarm) begin
            // 알람 모드: 도시 + " ALARM"
            case(world_state)
                3'd0: begin // "SEOUL ALARM"
                    l2[0]="S"; l2[1]="E"; l2[2]="O"; l2[3]="U"; l2[4]="L";
                    l2[5]=" "; l2[6]="A"; l2[7]="L"; l2[8]="A"; l2[9]="R"; l2[10]="M";
                end
                3'd1: begin // "BEIJING ALARM"
                    l2[0]="B"; l2[1]="E"; l2[2]="I"; l2[3]="J";
                    l2[4]="I"; l2[5]="N"; l2[6]="G";
                    l2[7]=" "; l2[8]="A"; l2[9]="L"; l2[10]="A"; l2[11]="R"; l2[12]="M";
                end
                3'd2: begin // "NEW YORK ALARM"
                    l2[0]="N"; l2[1]="E"; l2[2]="W"; l2[3]=" ";
                    l2[4]="Y"; l2[5]="O"; l2[6]="R"; l2[7]="K";
                    l2[8]=" "; l2[9]="A"; l2[10]="L"; l2[11]="A"; l2[12]="R"; l2[13]="M";
                end
                3'd3: begin // "LONDON ALARM"
                    l2[0]="L"; l2[1]="O"; l2[2]="N"; l2[3]="D";
                    l2[4]="O"; l2[5]="N";
                    l2[6]=" "; l2[7]="A"; l2[8]="L"; l2[9]="A"; l2[10]="R"; l2[11]="M";
                end
                3'd4: begin // "DUBAI ALARM"
                    l2[0]="D"; l2[1]="U"; l2[2]="B"; l2[3]="A"; l2[4]="I";
                    l2[5]=" "; l2[6]="A"; l2[7]="L"; l2[8]="A"; l2[9]="R"; l2[10]="M";
                end
                3'd5: begin // "SYDNEY ALARM"
                    l2[0]="S"; l2[1]="Y"; l2[2]="D"; l2[3]="N";
                    l2[4]="E"; l2[5]="Y";
                    l2[6]=" "; l2[7]="A"; l2[8]="L"; l2[9]="A"; l2[10]="R"; l2[11]="M";
                end
            endcase
        end else if (!is_stopwatch && !is_timer) begin
            // 시계 모드: 도시 이름만
            case(world_state)
                3'd0: begin
                    l2[0]="S"; l2[1]="E"; l2[2]="O"; l2[3]="U"; l2[4]="L";
                end
                3'd1: begin
                    l2[0]="B"; l2[1]="E"; l2[2]="I"; l2[3]="J";
                    l2[4]="I"; l2[5]="N"; l2[6]="G";
                end
                3'd2: begin
                    l2[0]="N"; l2[1]="E"; l2[2]="W"; l2[3]=" ";
                    l2[4]="Y"; l2[5]="O"; l2[6]="R"; l2[7]="K";
                end
                3'd3: begin
                    l2[0]="L"; l2[1]="O"; l2[2]="N"; l2[3]="D";
                    l2[4]="O"; l2[5]="N";
                end
                3'd4: begin
                    l2[0]="D"; l2[1]="U"; l2[2]="B"; l2[3]="A"; l2[4]="I";
                end
                3'd5: begin
                    l2[0]="S"; l2[1]="Y"; l2[2]="D"; l2[3]="N";
                    l2[4]="E"; l2[5]="Y";
                end
            endcase
        end else if (is_stopwatch && !is_timer) begin
            // 스톱워치 모드: 도시 + " STOP"
            case(world_state)
                3'd0: begin // "SEOUL STOP"
                    l2[0]="S"; l2[1]="E"; l2[2]="O"; l2[3]="U"; l2[4]="L";
                    l2[5]=" "; l2[6]="S"; l2[7]="T"; l2[8]="O"; l2[9]="P";
                end
                3'd1: begin // "BEIJING STOP"
                    l2[0]="B"; l2[1]="E"; l2[2]="I"; l2[3]="J";
                    l2[4]="I"; l2[5]="N"; l2[6]="G";
                    l2[7]=" "; l2[8]="S"; l2[9]="T"; l2[10]="O"; l2[11]="P";
                end
                3'd2: begin // "NEW YORK STOP"
                    l2[0]="N"; l2[1]="E"; l2[2]="W"; l2[3]=" ";
                    l2[4]="Y"; l2[5]="O"; l2[6]="R"; l2[7]="K";
                    l2[8]=" "; l2[9]="S"; l2[10]="T"; l2[11]="O"; l2[12]="P";
                end
                3'd3: begin // "LONDON STOP"
                    l2[0]="L"; l2[1]="O"; l2[2]="N"; l2[3]="D";
                    l2[4]="O"; l2[5]="N";
                    l2[6]=" "; l2[7]="S"; l2[8]="T"; l2[9]="O"; l2[10]="P";
                end
                3'd4: begin // "DUBAI STOP"
                    l2[0]="D"; l2[1]="U"; l2[2]="B"; l2[3]="A"; l2[4]="I";
                    l2[5]=" "; l2[6]="S"; l2[7]="T"; l2[8]="O"; l2[9]="P";
                end
                3'd5: begin // "SYDNEY STOP"
                    l2[0]="S"; l2[1]="Y"; l2[2]="D"; l2[3]="N";
                    l2[4]="E"; l2[5]="Y";
                    l2[6]=" "; l2[7]="S"; l2[8]="T"; l2[9]="O"; l2[10]="P";
                end
            endcase
        end else begin
            // 타이머 모드: 도시 + " TIMER"
            case(world_state)
                3'd0: begin // "SEOUL TIMER"
                    l2[0]="S"; l2[1]="E"; l2[2]="O"; l2[3]="U"; l2[4]="L";
                    l2[5]=" "; l2[6]="T"; l2[7]="I"; l2[8]="M"; l2[9]="E"; l2[10]="R";
                end
                3'd1: begin // "BEIJING TIMER"
                    l2[0]="B"; l2[1]="E"; l2[2]="I"; l2[3]="J";
                    l2[4]="I"; l2[5]="N"; l2[6]="G";
                    l2[7]=" "; l2[8]="T"; l2[9]="I"; l2[10]="M"; l2[11]="E"; l2[12]="R";
                end
                3'd2: begin // "NEW YORK TIMER"
                    l2[0]="N"; l2[1]="E"; l2[2]="W"; l2[3]=" ";
                    l2[4]="Y"; l2[5]="O"; l2[6]="R"; l2[7]="K";
                    l2[8]=" "; l2[9]="T"; l2[10]="I"; l2[11]="M"; l2[12]="E"; l2[13]="R";
                end
                3'd3: begin // "LONDON TIMER"
                    l2[0]="L"; l2[1]="O"; l2[2]="N"; l2[3]="D";
                    l2[4]="O"; l2[5]="N";
                    l2[6]=" "; l2[7]="T"; l2[8]="I"; l2[9]="M"; l2[10]="E"; l2[11]="R";
                end
                3'd4: begin // "DUBAI TIMER"
                    l2[0]="D"; l2[1]="U"; l2[2]="B"; l2[3]="A"; l2[4]="I";
                    l2[5]=" "; l2[6]="T"; l2[7]="I"; l2[8]="M"; l2[9]="E"; l2[10]="R";
                end
                3'd5: begin // "SYDNEY TIMER"
                    l2[0]="S"; l2[1]="Y"; l2[2]="D"; l2[3]="N";
                    l2[4]="E"; l2[5]="Y";
                    l2[6]=" "; l2[7]="T"; l2[8]="I"; l2[9]="M"; l2[10]="E"; l2[11]="R";
                end
            endcase
        end
    end

    // 버스로 패킹
    wire [127:0] lcd_line1_bus = {
        l1[15],l1[14],l1[13],l1[12],l1[11],l1[10],l1[9],l1[8],
        l1[7],l1[6],l1[5],l1[4],l1[3],l1[2],l1[1],l1[0]
    };

    wire [127:0] lcd_line2_bus = {
        l2[15],l2[14],l2[13],l2[12],l2[11],l2[10],l2[9],l2[8],
        l2[7],l2[6],l2[5],l2[4],l2[3],l2[2],l2[1],l2[0]
    };

    // 11) LCD 드라이버
lcd_text_driver lcd_drv (
        .clk_1k (clk_1k),
        .rst    (rst),
        .line1  (lcd_line1_bus),
        .line2  (lcd_line2_bus),
        .LCD_RS (LCD_RS),
        .LCD_RW (LCD_RW),
        .LCD_E  (LCD_E),
        .LCD_DATA(LCD_DATA)
    );

endmodule
