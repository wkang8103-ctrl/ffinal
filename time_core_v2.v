module time_core_v2(
    input clk_1k,
    input rst,
    input hour_up, hour_down,
    input min_up,  min_down,

    output reg [3:0] h_ten, h_one,
    output reg [3:0] m_ten, m_one,
    output reg [3:0] s_ten, s_one
);

    // ===============================  
    //  1kHz → 1Hz 분주
    // ===============================
    reg [9:0] div_cnt;
    wire one_sec = (div_cnt == 10'd999);

    always @(posedge clk_1k or posedge rst) begin
        if(rst)
            div_cnt <= 0;
        else if(one_sec)
            div_cnt <= 0;
        else
            div_cnt <= div_cnt + 1;
    end

    // ===============================  
    //  시/분/초 카운팅 + 수동 조정
    // ===============================
    always @(posedge clk_1k or posedge rst) begin
        if(rst) begin
            h_ten <= 0; h_one <= 0;
            m_ten <= 0; m_one <= 0;
            s_ten <= 0; s_one <= 0;
        end else begin

            // -------------------------
            //  시 조정 (up/down)
            // -------------------------
            if(hour_up) begin
                if(h_ten == 2 && h_one == 3) begin
                    h_ten <= 0; h_one <= 0;
                end else if(h_one == 9) begin
                    h_one <= 0; h_ten <= h_ten + 1;
                end else begin
                    h_one <= h_one + 1;
                end
            end else if(hour_down) begin
                if(h_ten == 0 && h_one == 0) begin
                    h_ten <= 2; h_one <= 3;
                end else if(h_one == 0) begin
                    h_one <= 9; h_ten <= h_ten - 1;
                end else begin
                    h_one <= h_one - 1;
                end
            end

            // -------------------------
            //  분 조정 (up/down)
            // -------------------------
            else if(min_up) begin
                if(m_ten == 5 && m_one == 9) begin
                    m_ten <= 0; m_one <= 0;
                end else if(m_one == 9) begin
                    m_one <= 0; m_ten <= m_ten + 1;
                end else begin
                    m_one <= m_one + 1;
                end
                s_ten <= 0; s_one <= 0;  // 분 조정 시 초 리셋
            end else if(min_down) begin
                if(m_ten == 0 && m_one == 0) begin
                    m_ten <= 5; m_one <= 9;
                end else if(m_one == 0) begin
                    m_one <= 9; m_ten <= m_ten - 1;
                end else begin
                    m_one <= m_one - 1;
                end
                s_ten <= 0; s_one <= 0;
            end

            // -------------------------
            //  자동 카운트 (1초마다)
            // -------------------------
            else if(one_sec) begin
                // 초 증가
                if(s_ten == 5 && s_one == 9) begin
                    s_ten <= 0; s_one <= 0;

                    // 분 증가
                    if(m_ten == 5 && m_one == 9) begin
                        m_ten <= 0; m_one <= 0;

                        // 시 증가
                        if(h_ten == 2 && h_one == 3) begin
                            h_ten <= 0; h_one <= 0;
                        end else if(h_one == 9) begin
                            h_one <= 0; h_ten <= h_ten + 1;
                        end else begin
                            h_one <= h_one + 1;
                        end
                    end else if(m_one == 9) begin
                        m_one <= 0; m_ten <= m_ten + 1;
                    end else begin
                        m_one <= m_one + 1;
                    end
                end else if(s_one == 9) begin
                    s_one <= 0; 
                    s_ten <= s_ten + 1;
                end else begin
                    s_one <= s_one + 1;
                end
            end
        end
    end
endmodule
