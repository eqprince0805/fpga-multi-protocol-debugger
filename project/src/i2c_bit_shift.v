module i2c_bit_shift(
    input        clk,
    input        reset_n,

    input  [1:0]      mode,        // 1: 100k (STD), 2: 400k (FAST) 0: 用于选择是否激活
    input  [5:0] cmd,
    input        go,
    output reg [7:0] rx_data,
    input  [7:0] tx_data,
    output reg      trans_done,
    output reg      ack_o,
    output reg      i2c_sclk,
    inout           i2c_sdat
);
    // SYS 50MHz（若不同请改 SYS_CLOCK）
    parameter SYS_CLOCK     = 60_000_000;
    parameter SCL_CLOCK_STA = 100_000;
    parameter SCL_CLOCK_FAS = 400_000;

    localparam SCL_CNT_STA_M = SYS_CLOCK/SCL_CLOCK_STA/4 - 1;
    localparam SCL_CNT_FAS_M = SYS_CLOCK/SCL_CLOCK_FAS/4 - 1;

    reg i2c_sdat_o;      // 0=拉低，1=释放（配合 oe）
    reg i2c_sdat_oe;     // 1=输出有效（只输出0），0=高阻
    assign i2c_sdat = (!i2c_sdat_o && i2c_sdat_oe) ? 1'b0 : 1'bz;

    localparam 
        WR   = 6'b000001,
        STA  = 6'b000010,
        RD   = 6'b000100,
        STO  = 6'b001000,
        ACK  = 6'b010000,
        NACK = 6'b100000;

    reg   [1:0]    mode_r;
    always @(posedge clk or negedge reset_n)
        if (!reset_n) mode_r <= 1'b0; else mode_r <= mode;

    reg [19:0] div_cnt;
    reg        en_div_cnt;

    wire [19:0] scl_cnt_max = mode_r ? SCL_CNT_FAS_M : SCL_CNT_STA_M;
    wire        sclk_plus   = (div_cnt == scl_cnt_max);

    always @(posedge clk or negedge reset_n)
        if(!reset_n) div_cnt <= 20'd0;
        else if(en_div_cnt) begin
            if(div_cnt < scl_cnt_max) div_cnt <= div_cnt + 1'b1;
            else div_cnt <= 0;
        end else div_cnt <= 0;

    reg [7:0] state;
    reg [4:0] cnt;

    localparam
        IDLE      = 8'b00000001,
        GEN_STA   = 8'b00000010,
        WR_DATA   = 8'b00000100,
        RD_DATA   = 8'b00001000,
        CHECK_ACK = 8'b00010000,
        GEN_ACK   = 8'b00100000,
        GEN_STO   = 8'b01000000;

    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            rx_data <= 8'd0; i2c_sdat_oe <= 1'b0; en_div_cnt <= 1'b0;
            i2c_sdat_o <= 1'b1; trans_done <= 1'b0; ack_o <= 1'b0;
            i2c_sclk <= 1'b0; state<=IDLE; cnt<=5'd0;
        end else begin
            case(state)
            IDLE: begin
                trans_done <= 1'b0; i2c_sdat_oe<=1'b1;
                if (go) begin
                    en_div_cnt<=1'b1;
                    if (cmd & STA) state<=GEN_STA;
                    else if (cmd & WR) state<=WR_DATA;
                    else if (cmd & RD) state<=RD_DATA;
                    else state<=IDLE;
                end else begin
                    en_div_cnt<=1'b0; state<=IDLE;
                end
            end
            GEN_STA: if (sclk_plus) begin
                cnt <= (cnt==3)?5'd0:(cnt+1'b1);
                case(cnt)
                    0: begin i2c_sdat_o<=1;  i2c_sdat_oe<=1'b1; end
                    1: begin i2c_sclk<=1; end
                    2: begin i2c_sdat_o<=0; i2c_sclk<=1; end
                    3: begin i2c_sclk<=0; end
                endcase
                if (cnt==3) begin
                    if (cmd & WR) state<=WR_DATA; else if(cmd & RD) state<=RD_DATA;
                end
            end
            WR_DATA: if (sclk_plus) begin
                cnt <= (cnt==31)?5'd0:(cnt+1'b1);
                case(cnt)
                    0,4,8,12,16,20,24,28: begin i2c_sdat_o<=tx_data[7-cnt[4:2]]; i2c_sdat_oe<=1'b1; end
                    1,5,9,13,17,21,25,29: i2c_sclk<=1;
                    2,6,10,14,18,22,26,30: i2c_sclk<=1;
                    3,7,11,15,19,23,27,31: i2c_sclk<=0;
                endcase
                if (cnt==31) state<=CHECK_ACK;
            end
            RD_DATA: if (sclk_plus) begin
                cnt <= (cnt==31)?5'd0:(cnt+1'b1);
                case(cnt)
                    0,4,8,12,16,20,24,28: begin i2c_sdat_oe<=1'b0; i2c_sclk<=0; end
                    1,5,9,13,17,21,25,29: i2c_sclk<=1;
                    2,6,10,14,18,22,26,30: begin i2c_sclk<=1; rx_data<={rx_data[6:0],i2c_sdat}; end
                    3,7,11,15,19,23,27,31: i2c_sclk<=0;
                endcase
                if (cnt==31) state<=GEN_ACK;
            end
            CHECK_ACK: if (sclk_plus) begin
                cnt <= (cnt==3)?5'd0:(cnt+1'b1);
                case(cnt)
                    0: begin i2c_sdat_oe<=1'b0; i2c_sclk<=0; end
                    1: i2c_sclk<=1;
                    2: begin ack_o<=i2c_sdat; i2c_sclk<=1; end
                    3: i2c_sclk<=0;
                endcase
                if (cnt==3) begin
                    if (cmd & STO) state<=GEN_STO;
                    else begin state<=IDLE; trans_done<=1'b1; end
                end
            end
            GEN_ACK: if (sclk_plus) begin
                cnt <= (cnt==3)?5'd0:(cnt+1'b1);
                case(cnt)
                    0: begin i2c_sdat_oe<=1'b1; i2c_sclk<=0;
                         if (cmd & ACK) i2c_sdat_o<=1'b0; else if (cmd & NACK) i2c_sdat_o<=1'b1;
                       end
                    1: i2c_sclk<=1;
                    2: i2c_sclk<=1;
                    3: i2c_sclk<=0;
                endcase
                if (cnt==3) begin
                    if (cmd & STO) state<=GEN_STO;
                    else begin state<=IDLE; trans_done<=1'b1; end
                end
            end
            GEN_STO: if (sclk_plus) begin
                cnt <= (cnt==3)?5'd0:(cnt+1'b1);
                case(cnt)
                    0: begin i2c_sdat_o<=0; i2c_sdat_oe<=1'b1; end
                    1: i2c_sclk<=1;
                    2: begin i2c_sdat_o<=1; i2c_sclk<=1; end
                    3: i2c_sclk<=1;
                endcase
                if (cnt==3) begin trans_done<=1'b1; state<=IDLE; end
            end
            default: state<=IDLE;
            endcase
        end
    end
endmodule
