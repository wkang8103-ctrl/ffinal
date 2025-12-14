module seg8_driver (
    input        clk_1k,      // 1kHz 클럭
    input        rst,         // 리셋
    input  [3:0] d7,          // 가장 왼쪽 자리
    input  [3:0] d6,
    input  [3:0] d5,
    input  [3:0] d4,
    input  [3:0] d3,
    input  [3:0] d2,
    input  [3:0] d1,
    input  [3:0] d0,          // 가장 오른쪽 자리
    output reg [7:0] seg_com, // 자리 선택 (active low)
    output      [7:0] seg_data
);

    reg [2:0] scan_cnt;   // 0~7
    reg [3:0] cur_bcd;

    // 8자리 순환 스캔
    always @(posedge clk_1k or posedge rst) begin
        if (rst)
            scan_cnt <= 3'd0;
        else
            scan_cnt <= scan_cnt + 3'd1;
    end

    always @(*) begin
        case (scan_cnt)
            3'd0: begin
    // d0 자리: 항상 OFF (blank)
    seg_com = 8'b1111_1111;  // 아무 자리도 선택 안 함
    cur_bcd = d0;            // 값은 의미 없지만 그대로 둬도 됨
end
3'd1: begin
    // d1 자리: 항상 OFF (blank)
    seg_com = 8'b1111_1111;
    cur_bcd = d1;
end

            3'd2: begin
                seg_com = 8'b1111_1011; // d2
                cur_bcd = d2;
            end
            3'd3: begin
                seg_com = 8'b1111_0111; // d3
                cur_bcd = d3;
            end
            3'd4: begin
                seg_com = 8'b1110_1111; // d4
                cur_bcd = d4;
            end
            3'd5: begin
                seg_com = 8'b1101_1111; // d5
                cur_bcd = d5;
            end
            3'd6: begin
                seg_com = 8'b1011_1111; // d6
                cur_bcd = d6;
            end
            3'd7: begin
                seg_com = 8'b0111_1111; // d7 (왼쪽 끝)
                cur_bcd = d7;
            end
            default: begin
                seg_com = 8'b1111_1111;
                cur_bcd = 4'd0;
            end
        endcase
    end

    // 기존 seg_decoder 재사용
    seg_decoder u_seg_dec (
        .bcd     (cur_bcd),
        .seg_data(seg_data)
    );

endmodule
