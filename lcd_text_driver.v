module lcd_text_driver(
    input        clk_1k,
    input        rst,
    input  [8*16-1:0] line1,   // {l1[15],...,l1[0]}
    input  [8*16-1:0] line2,   // {l2[15],...,l2[0]}
    output reg   LCD_RS,
    output reg   LCD_RW,
    output reg   LCD_E,
    output reg [7:0] LCD_DATA
);

    // 상태 정의
    localparam ST_INIT        = 4'd0;
    localparam ST_FUNC_SET    = 4'd1;
    localparam ST_DISP_ONOFF  = 4'd2;
    localparam ST_ENTRY_MODE  = 4'd3;
    localparam ST_LINE1_ADDR  = 4'd4;
    localparam ST_LINE1_WRITE = 4'd5;
    localparam ST_LINE2_ADDR  = 4'd6;
    localparam ST_LINE2_WRITE = 4'd7;

    reg [3:0] state;
    reg [9:0] cnt;        // 간단한 delay용
    reg [4:0] idx;        // 0~15 문자 index
    reg       e_phase;    // E high/low 단계

    // line 버스에서 idx번째 문자 추출
function [7:0] get_char;
    input [8*16-1:0] bus;
    input [4:0]      index; // 0~15, 0 = 맨 왼쪽
    begin
        // bus = { [15], [14], ..., [0] }
        // ---> index 0 => l[0], index 1 => l[1] ... 이 되도록
        get_char = bus[8*index +: 8];
    end
endfunction


    // RW는 항상 write
    always @(posedge clk_1k or posedge rst) begin
        if (rst) begin
            state    <= ST_INIT;
            cnt      <= 0;
            idx      <= 0;
            e_phase  <= 0;
            LCD_RS   <= 0;
            LCD_RW   <= 0;
            LCD_E    <= 0;
            LCD_DATA <= 8'h00;
        end else begin
            LCD_RW <= 1'b0; // 항상 write
            case (state)
                // ----------------------------------------
                // 전원 인가 후 대기 (약간 넉넉히)
                // ----------------------------------------
                ST_INIT: begin
                    LCD_RS <= 0; LCD_E <= 0; LCD_DATA <= 8'h00;
                    if (cnt == 10'd50) begin   // 50ms 정도 (1kHz 기준)
                        cnt   <= 0;
                        state <= ST_FUNC_SET;
                        e_phase <= 0;
                    end else
                        cnt <= cnt + 1;
                end

                // Function Set: 0x38 (8bit, 2line) 
                ST_FUNC_SET: begin
                    LCD_RS   <= 0;
                    LCD_DATA <= 8'b0011_1000; // 0x38
                    if (!e_phase) begin
                        LCD_E   <= 1'b1;
                        e_phase <= 1'b1;
                    end else begin
                        LCD_E   <= 1'b0;
                        e_phase <= 1'b0;
                        state   <= ST_DISP_ONOFF;
                    end
                end

                // Display ON/OFF: 0x0F (display ON, cursor ON, blink ON)
                ST_DISP_ONOFF: begin
                    LCD_RS   <= 0;
                    LCD_DATA <= 8'b0000_1111; // 0x0F
                    if (!e_phase) begin
                        LCD_E   <= 1'b1;
                        e_phase <= 1'b1;
                    end else begin
                        LCD_E   <= 1'b0;
                        e_phase <= 1'b0;
                        state   <= ST_ENTRY_MODE;
                    end
                end

                // Entry mode set: 0x06 (cursor right, no shift)
                ST_ENTRY_MODE: begin
                    LCD_RS   <= 0;
                    LCD_DATA <= 8'b0000_0110; // 0x06
                    if (!e_phase) begin
                        LCD_E   <= 1'b1;
                        e_phase <= 1'b1;
                    end else begin
                        LCD_E   <= 1'b0;
                        e_phase <= 1'b0;
                        state   <= ST_LINE1_ADDR;
                    end
                end

                // Line1 address set: 0x80
                ST_LINE1_ADDR: begin
                    LCD_RS   <= 0;
                    LCD_DATA <= 8'b1000_0000; // address 0
                    if (!e_phase) begin
                        LCD_E   <= 1'b1;
                        e_phase <= 1'b1;
                        idx     <= 0;
                    end else begin
                        LCD_E   <= 1'b0;
                        e_phase <= 1'b0;
                        state   <= ST_LINE1_WRITE;
                    end
                end

                // Line1 write 16 chars
                ST_LINE1_WRITE: begin
                    LCD_RS   <= 1;
                    LCD_DATA <= get_char(line1, idx);
                    if (!e_phase) begin
                        LCD_E   <= 1'b1;
                        e_phase <= 1'b1;
                    end else begin
                        LCD_E   <= 1'b0;
                        e_phase <= 1'b0;
                        if (idx == 5'd15) begin
                            idx   <= 0;
                            state <= ST_LINE2_ADDR;
                        end else begin
                            idx <= idx + 1;
                        end
                    end
                end

                // Line2 address set: 0xC0
                ST_LINE2_ADDR: begin
                    LCD_RS   <= 0;
                    LCD_DATA <= 8'b1100_0000; // address 0x40
                    if (!e_phase) begin
                        LCD_E   <= 1'b1;
                        e_phase <= 1'b1;
                        idx     <= 0;
                    end else begin
                        LCD_E   <= 1'b0;
                        e_phase <= 1'b0;
                        state   <= ST_LINE2_WRITE;
                    end
                end

                // Line2 write 16 chars
                ST_LINE2_WRITE: begin
                    LCD_RS   <= 1;
                    LCD_DATA <= get_char(line2, idx);
                    if (!e_phase) begin
                        LCD_E   <= 1'b1;
                        e_phase <= 1'b1;
                    end else begin
                        LCD_E   <= 1'b0;
                        e_phase <= 1'b0;
                        if (idx == 5'd15) begin
                            idx   <= 0;
                            state <= ST_LINE1_ADDR; // 계속 반복해서 갱신
                        end else begin
                            idx <= idx + 1;
                        end
                    end
                end

                default: begin
                    state <= ST_INIT;
                end
            endcase
        end
    end

endmodule

