module timer_core (
    input        clk_1k,     // 1kHz 입력 클럭
    input        rst,        // 동기 리셋 (active high)

    // 타이머 설정용 입력 (버튼 등에서 1클럭 펄스로 들어온다고 가정)
    input        t_hour_up,      // 타이머 시간 +1시간
    input        t_hour_down,    // 타이머 시간 -1시간
    input        t_min_up,       // 타이머 분   +1분
    input        t_min_down,     // 타이머 분   -1분

    input        t_run,          // 1이면 카운트다운 진행, 0이면 정지
    input        t_clear,        // 1 펄스면 00:00:00으로 초기화

    // BCD 출력 (시:분:초)
    output reg [3:0] t_h_ten,
    output reg [3:0] t_h_one,
    output reg [3:0] t_m_ten,
    output reg [3:0] t_m_one,
    output reg [3:0] t_s_ten,
    output reg [3:0] t_s_one,

    // 현재 값이 00:00:00인지 표시 (알람 조건에 사용)
    output      t_is_zero,
    // clock_top에서 사용하는 "타이머 완료 플래그"
    output      t_done
);

    // =========================================================
    // 1) 1kHz → 1Hz 분주 (time_core_v2와 동일 방식)
    // =========================================================
    reg [9:0] div_cnt;
    wire one_sec = (div_cnt == 10'd999);

    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            div_cnt <= 10'd0;
        end else if (t_clear) begin
            div_cnt <= 10'd0;
        end else if (one_sec) begin
            div_cnt <= 10'd0;
        end else begin
            div_cnt <= div_cnt + 10'd1;
        end
    end

    // =========================================================
    // 2) 현재 값이 00:00:00인지 판단
    // =========================================================
    assign t_is_zero =
        (t_h_ten == 4'd0) && (t_h_one == 4'd0) &&
        (t_m_ten == 4'd0) && (t_m_one == 4'd0) &&
        (t_s_ten == 4'd0) && (t_s_one == 4'd0);

    // t_done은 "현재 0인가?"를 그대로 전달
    assign t_done = t_is_zero;

    // =========================================================
    // 3) 시/분/초 BCD 레지스터
    //      - 시 : 00 ~ 23
    //      - 분 : 00 ~ 59
    //      - 초 : 00 ~ 59 (카운트다운용)
    // =========================================================
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            t_h_ten <= 4'd0; t_h_one <= 4'd0;
            t_m_ten <= 4'd0; t_m_one <= 4'd0;
            t_s_ten <= 4'd0; t_s_one <= 4'd0;

        end else if (t_clear) begin
            // 타이머 초기화: 00:00:00
            t_h_ten <= 4'd0; t_h_one <= 4'd0;
            t_m_ten <= 4'd0; t_m_one <= 4'd0;
            t_s_ten <= 4'd0; t_s_one <= 4'd0;

        end else begin
            // -------------------------------------------------
            //  우선순위 : 수동 설정 > 카운트다운
            // -------------------------------------------------

            // -----------------------------
            //  1) 시간 +1시간
            // -----------------------------
            if (t_hour_up) begin
                // 시 범위: 00 ~ 23
                if (t_h_ten == 4'd2 && t_h_one == 4'd3) begin
                    // 23 -> 00
                    t_h_ten <= 4'd0;
                    t_h_one <= 4'd0;
                end else if (t_h_one == 4'd9) begin
                    // x9 -> (x+1)0
                    t_h_one <= 4'd0;
                    t_h_ten <= t_h_ten + 4'd1;
                end else begin
                    t_h_one <= t_h_one + 4'd1;
                end
                // 수동 변경 시 초는 00으로
                t_s_ten <= 4'd0;
                t_s_one <= 4'd0;

            // -----------------------------
            //  2) 시간 -1시간
            // -----------------------------
            end else if (t_hour_down) begin
                // 00 -> 23
                if (t_h_ten == 4'd0 && t_h_one == 4'd0) begin
                    t_h_ten <= 4'd2;
                    t_h_one <= 4'd3;
                end else if (t_h_one == 4'd0) begin
                    t_h_one <= 4'd9;
                    t_h_ten <= t_h_ten - 4'd1;
                end else begin
                    t_h_one <= t_h_one - 4'd1;
                end
                t_s_ten <= 4'd0;
                t_s_one <= 4'd0;

            // -----------------------------
            //  3) 분 +1분
            // -----------------------------
            end else if (t_min_up) begin
                // 분 범위: 00 ~ 59
                if (t_m_ten == 4'd5 && t_m_one == 4'd9) begin
                    // 59 -> 00
                    t_m_ten <= 4'd0;
                    t_m_one <= 4'd0;
                end else if (t_m_one == 4'd9) begin
                    t_m_one <= 4'd0;
                    t_m_ten <= t_m_ten + 4'd1;
                end else begin
                    t_m_one <= t_m_one + 4'd1;
                end
                t_s_ten <= 4'd0;
                t_s_one <= 4'd0;

            // -----------------------------
            //  4) 분 -1분  (요구사항: n시 00분 → n-1시 59분)
            // -----------------------------
            end else if (t_min_down) begin
                if (t_m_ten == 4'd0 && t_m_one == 4'd0) begin
                    // 현재 분이 00분인 경우
                    if (t_h_ten == 4'd0 && t_h_one == 4'd0) begin
                        // 0시 00분 → 23시 59분 (전체 범위 래핑)
                        t_h_ten <= 4'd2; t_h_one <= 4'd3;
                        t_m_ten <= 4'd5; t_m_one <= 4'd9;
                    end else begin
                        // n시 00분 (n>0) → (n-1)시 59분
                        // 시에서 1시간 빌려오기 (시간 -1시간 로직 재사용)
                        if (t_h_ten == 4'd0 && t_h_one == 4'd0) begin
                            t_h_ten <= 4'd2; t_h_one <= 4'd3;
                        end else if (t_h_one == 4'd0) begin
                            t_h_one <= 4'd9;
                            t_h_ten <= t_h_ten - 4'd1;
                        end else begin
                            t_h_one <= t_h_one - 4'd1;
                        end
                        t_m_ten <= 4'd5;
                        t_m_one <= 4'd9;
                    end
                end else if (t_m_one == 4'd0) begin
                    // x0분 → (x-1)9분
                    t_m_one <= 4'd9;
                    t_m_ten <= t_m_ten - 4'd1;
                end else begin
                    t_m_one <= t_m_one - 4'd1;
                end
                // 요구사항에서 초는 따로 말 안 했지만, 일관성 있게 00으로
                t_s_ten <= 4'd0;
                t_s_one <= 4'd0;

            // -----------------------------
            //  5) 자동 카운트다운 (1초마다, t_run == 1일 때만)
            // -----------------------------
            end else if (one_sec && t_run) begin
                // 00:00:00이면 더 이상 내려가지 않고 유지
                if (t_is_zero) begin
                    // 아무 것도 하지 않음 (0에서 멈춤)
                    t_h_ten <= t_h_ten;
                    t_h_one <= t_h_one;
                    t_m_ten <= t_m_ten;
                    t_m_one <= t_m_one;
                    t_s_ten <= t_s_ten;
                    t_s_one <= t_s_one;
                end else begin
                    // 1초 감소 로직
                    if (t_s_one > 4'd0) begin
                        // 초의 일의 자리만 1 감소
                        t_s_one <= t_s_one - 4'd1;
                    end else begin
                        // t_s_one == 0
                        if (t_s_ten > 4'd0) begin
                            // Sx -> (Sx-1, 9)
                            t_s_ten <= t_s_ten - 4'd1;
                            t_s_one <= 4'd9;
                        end else begin
                            // 초 00 -> 59로 만들고, 분에서 1 감소
                            t_s_ten <= 4'd5;
                            t_s_one <= 4'd9;

                            // 이제 분 감소
                            if (t_m_one > 4'd0) begin
                                t_m_one <= t_m_one - 4'd1;
                            end else begin
                                // t_m_one == 0
                                if (t_m_ten > 4'd0) begin
                                    t_m_ten <= t_m_ten - 4'd1;
                                    t_m_one <= 4'd9;
                                end else begin
                                    // 분 00 -> 59로 만들고, 시에서 1 감소
                                    t_m_ten <= 4'd5;
                                    t_m_one <= 4'd9;

                                    // 시 감소
                                    if (t_h_one > 4'd0) begin
                                        t_h_one <= t_h_one - 4'd1;
                                    end else begin
                                        // t_h_one == 0
                                        if (t_h_ten > 4'd0) begin
                                            t_h_ten <= t_h_ten - 4'd1;
                                            t_h_one <= 4'd9;
                                        end else begin
                                            // 이 경우는 이론상 t_is_zero가 이미 true였어야 하므로
                                            // 안전하게 00:00:00으로 맞춰둠
                                            t_h_ten <= 4'd0; t_h_one <= 4'd0;
                                            t_m_ten <= 4'd0; t_m_one <= 4'd0;
                                            t_s_ten <= 4'd0; t_s_one <= 4'd0;
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            // 그 외에는 유지
        end
    end

endmodule
