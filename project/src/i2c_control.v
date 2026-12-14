module i2c_control(
    input        clk,
    input        reset_n,

    input        mode,            // 0:100k  1:400k
    input        wreg_req,
    input        rreg_req,
    input  [15:0]addr,
    input        addr_mode,       // 0:8-bit addr, 1:16-bit addr
    input  [7:0] wrdata,
    output reg [7:0] rddata,
    input  [7:0] device_id,       // 8-bit（如 0xA0）
    //output reg   rw_done,
    output reg read_done,         //完成信号
    output reg write_done,        //写完成信号
    output reg   ack,

    output       i2c_sclk,
    inout        i2c_sdat
);
    reg [5:0] cmd;
    reg [7:0] tx_data;
    wire      trans_done;
    wire      ack_o;
    reg       go;

    wire [15:0] reg_addr = addr_mode ? addr : {addr[7:0], addr[15:8]};
    wire [7:0]  rx_data;

    localparam 
        WR   = 6'b000001,
        STA  = 6'b000010,
        RD   = 6'b000100,
        STO  = 6'b001000,
        ACKB = 6'b010000,
        NACK = 6'b100000;

    i2c_bit_shift u_bit(
        .clk        (clk),
        .reset_n    (reset_n),
        .mode       (mode),
        .cmd        (cmd),
        .go         (go),
        .rx_data    (rx_data),
        .tx_data    (tx_data),
        .trans_done (trans_done),
        .ack_o      (ack_o),
        .i2c_sclk   (i2c_sclk),
        .i2c_sdat   (i2c_sdat)
    );

    reg [6:0] state;
    reg [7:0] cnt;

    localparam
        IDLE         = 7'b0000001,
        WR_REG       = 7'b0000010,
        WAIT_WR_DONE = 7'b0000100,
        WR_REG_DONE  = 7'b0001000,
        RD_REG       = 7'b0010000,
        WAIT_RD_DONE = 7'b0100000,
        RD_REG_DONE  = 7'b1000000;

    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            cmd<=0; tx_data<=0; go<=1'b0; rddata<=8'd0; state<=IDLE; ack<=1'b0; //rw_done<=1'b0; 
            read_done <= 1'b0;
            write_done <= 1'b1;
            cnt<=8'd0;
        end else begin
            case(state)
            IDLE: begin
                cnt<=8'd0; ack<=1'b0; //rw_done<=1'b0;
                if (wreg_req) state<=WR_REG;
                else if (rreg_req) state<=RD_REG;
            end
            // 写：STA+devW, [addrH?], [addrL], data+STO
            WR_REG: begin
                state<=WAIT_WR_DONE;
                case(cnt)
                    0: write_byte(WR|STA, device_id);
                    1: write_byte(WR, reg_addr[15:8]);
                    2: write_byte(WR, reg_addr[7:0]);
                    3: write_byte(WR|STO, wrdata);
                endcase
            end
            WAIT_WR_DONE: begin
                go<=1'b0;
                if (trans_done) begin
                    ack <= ack | ack_o;
                    case(cnt)
                        0: begin cnt<=1; state<=WR_REG; end
                        1: begin state<=WR_REG; cnt <= addr_mode ? 2 : 3; end
                        2: begin cnt<=3; state<=WR_REG; end
                        3: state<=WR_REG_DONE;
                    endcase
                end
            end
            WR_REG_DONE: begin
                //rw_done<=1'b1; 
                write_done <= 1'b1;
                state<=IDLE;
            end
            // 读：STA+devW, [addrH?], [addrL], STA+devR, read+NACK+STO
            RD_REG: begin
                state<=WAIT_RD_DONE;
                case(cnt)
                    0: write_byte(WR|STA, device_id);
                    1: write_byte(WR, reg_addr[15:8]);
                    2: write_byte(WR, reg_addr[7:0]);
                    3: write_byte(WR|STA, device_id|8'd1);
                    4: read_byte(RD|NACK|STO);
                endcase
            end
            WAIT_RD_DONE: begin
                go<=1'b0;
                if (trans_done) begin
                    if (cnt<=3) ack <= ack | ack_o;
                    case(cnt)
                        0: begin cnt<=1; state<=RD_REG; end
                        1: begin state<=RD_REG; cnt <= addr_mode ? 2 : 3; end
                        2: begin cnt<=3; state<=RD_REG; end
                        3: begin cnt<=4; state<=RD_REG; end
                        4: state<=RD_REG_DONE;
                    endcase
                end
            end
            RD_REG_DONE: begin
                //rw_done<=1'b1; 
                rddata<=rx_data; state<=IDLE;
                read_done <= 1'b1;
            end
            default: state<=IDLE;
            endcase
        end
    end

    task read_byte(input [5:0] c); begin cmd<=c; go<=1'b1; end endtask
    task write_byte(input [5:0] c, input [7:0] d); begin cmd<=c; tx_data<=d; go<=1'b1; end endtask
endmodule
