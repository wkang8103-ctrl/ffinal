module sw_core (
    input clk_1k,
    input rst,

    input sw_run,     // 1이면 카운트, 0이면 정지
    input sw_clear,   // 1-pulse로 들어오는 동기 클리어

    output reg [3:0] sw_h_ten,
    output reg [3:0] sw_h_one,
    output reg [3:0] sw_m_ten,
    output reg [3:0] sw_m_one,
    output reg [3:0] sw_s_ten,
    output reg [3:0] sw_s_one
);

    // ======================================================
    // 1kHz -> 1Hz 분주
    // ======================================================
    reg [9:0] div_cnt;
    wire one_sec = (div_cnt == 10'd999);

    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            div_cnt <= 10'd0;
        end else if (sw_clear) begin
            // 스톱워치 초기화할 때 분주 카운터도 같이 리셋
            div_cnt <= 10'd0;
        end else if (one_sec) begin
            div_cnt <= 10'd0;
        end else begin
            div_cnt <= div_cnt + 10'd1;
        end
    end

    // ======================================================
    // 시/분/초 BCD 카운트
    //   - sw_clear: 00:00:00으로 즉시 초기화
    //   - sw_run == 1 && one_sec일 때마다 1초 증가
    //   - 23:59:59 다음은 00:00:00
    // ======================================================
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            sw_h_ten <= 4'd0; sw_h_one <= 4'd0;
            sw_m_ten <= 4'd0; sw_m_one <= 4'd0;
            sw_s_ten <= 4'd0; sw_s_one <= 4'd0;
        end else if (sw_clear) begin
            sw_h_ten <= 4'd0; sw_h_one <= 4'd0;
            sw_m_ten <= 4'd0; sw_m_one <= 4'd0;
            sw_s_ten <= 4'd0; sw_s_one <= 4'd0;
        end else if (one_sec && sw_run) begin
            // --- 초 증가 ---
            if (sw_s_ten == 4'd5 && sw_s_one == 4'd9) begin
                sw_s_ten <= 4'd0;
                sw_s_one <= 4'd0;

                // --- 분 증가 ---
                if (sw_m_ten == 4'd5 && sw_m_one == 4'd9) begin
                    sw_m_ten <= 4'd0;
                    sw_m_one <= 4'd0;

                    // --- 시 증가 (24시간 형태: 00~23) ---
                    if (sw_h_ten == 4'd2 && sw_h_one == 4'd3) begin
                        sw_h_ten <= 4'd0;
                        sw_h_one <= 4'd0;
                    end else if (sw_h_one == 4'd9) begin
                        sw_h_one <= 4'd0;
                        sw_h_ten <= sw_h_ten + 4'd1;
                    end else begin
                        sw_h_one <= sw_h_one + 4'd1;
                    end

                end else if (sw_m_one == 4'd9) begin
                    sw_m_one <= 4'd0;
                    sw_m_ten <= sw_m_ten + 4'd1;
                end else begin
                    sw_m_one <= sw_m_one + 4'd1;
                end

            end else if (sw_s_one == 4'd9) begin
                sw_s_one <= 4'd0;
                sw_s_ten <= sw_s_ten + 4'd1;
            end else begin
                sw_s_one <= sw_s_one + 4'd1;
            end
        end
        // sw_run == 0 이거나 one_sec == 0이면 값 유지
    end

endmodule
