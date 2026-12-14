// cdc_bridge.v —— USB CDC(EP2) ↔ UART / SPI / I2C / PWM（精简版，无回包）
//  - 配置命令：SPI_CFG / I2C_CFG / UART_CFG / PWM_CFG 只应用配置不回包
//  - 数据下行：UART_TX / SPI_XFER 直接把 payload 流向外设，不回包
//  - I2C_RW：在桥里触发一次 rreg/wreg（等 rw_done 结束），不回包
//  - PWM_EN：1 字节开关（bit0），不回包
//  - ep2_in_* 恒为 0（本模块不回包）
//  - mode：0=idle, 1=SPI, 2=I2C, 3=UART, 4=PWM
module cdc_bridge #(
    parameter CLK_HZ = 60_000_000
)(
    input  wire        clk,
    input  wire        rst,

    // EP2 OUT
    input  wire        ep2_out_dval,
    input  wire [7:0]  ep2_out_data,
    output wire        ep2_out_rdy,

    // EP2 IN（本模块不回包）
//    output wire        ep2_in_dval,
//    output wire [7:0]  ep2_in_data,

    // ================== UART ==================
    output reg         uart_en_o,
    output reg [31:0]  uart_baud_o,
    output reg  [7:0]  uart_parity_o,
    output reg  [7:0]  uart_stopbits_o,
    output reg  [7:0]  uart_databits_o,

//    output reg  [7:0]  uart_tx_data,
//    output reg         uart_tx_val,
    //input  wire        uart_tx_busy,

    // ================== SPI ===================
   // output reg         start,
    //output reg  [7:0]  spi_tx_byte,
   // input  wire        spi_ready,
    //input  wire        spi_rx_valid,   // 未用，但保留
    //input  wire [7:0]  spi_rx_byte,    // 未用，但保留
    //output reg         spi_hold_cs,

    output reg [31:0]  freq_div,
    //output reg [7:0]   spi_mode_o,      // {CPOL,CPHA}[1:0]
    output reg         cpol,
    output reg         cpha,
    //output reg [7:0]   spi_bit_order_o, // 0=MSB,1=LSB

    // ================== I2C ===================
    output reg         i2c_mode_o,        // 0=100k, 1=400k
    output reg         i2c_wreg_req_o,    // 1拍脉冲
    output reg         i2c_rreg_req_o,    // 1拍脉冲
    output reg [15:0]  i2c_addr_o,
    output reg         i2c_addr_mode_o,   // 1=16b, 0=8b
    output reg [7:0]   i2c_wrdata_o,
    output reg [7:0]   i2c_device_id_o,
    //input  wire [7:0]  i2c_rddata_i,      // 未回包，不用
    //input  wire        i2c_rw_done_i,
    //input  wire        i2c_ack_i,         // 未回包，不用
    input read_done_i,                      //I2C读已完成
    input write_done_i,                     //I2C写已完成

    input  tx_ready,                            //tx_ready标志位，用于判定是否处于空闲状态

    // ================== PWM ===================
    output reg         pwm_en_o,
    output reg [15:0]  pwm_period_o,
    output reg [15:0]  pwm_pwidth_o,

    // 观察/联动：当前模式
    output reg  [2:0]  mode,               // 0=idle, 1=SPI, 2=I2C, 3=UART, 4=PWM
    output reg tx_en,                          //接到所有外设，用于启动外设的收发
    output reg [7:0] tx_data,               //接到所有外设，外设发射的数据
    output reg restart                     //启动SPI接收
);

    assign ep2_out_rdy = tx_ready_reg;
    // 协议
    localparam [7:0] STX0 = 8'h55, STX1 = 8'hAA;
    localparam [7:0] CMD_SPI_CFG = 8'h01;
    localparam [7:0] CMD_SPI_XFER= 8'h02;
    localparam [7:0] CMD_I2C_CFG = 8'h03;
    localparam [7:0] CMD_I2C_RW  = 8'h04;
    localparam [7:0] CMD_UART_CFG= 8'h05;
    localparam [7:0] CMD_UART_TX = 8'h06;
    localparam [7:0] CMD_PWM_CFG = 8'h07;  // 新增：PWM 配置（period/pulse）
    localparam [7:0] CMD_PWM_EN  = 8'h08;  // 新增：PWM 使能（1B）
    localparam [7:0] CMD_PWM_MEASURE = 8'h09;       //新增PWM波测频率、占空比
    // 缺省
    localparam [31:0] DEF_SCK   = 32'd1_000_000;
    localparam [7:0]  DEF_SMODE = 8'd0;
    localparam [7:0]  DEF_SBITO = 8'd0;
    localparam [31:0] DEF_BAUD  = 32'd115200;
    localparam [7:0]  DEF_PARI  = 8'd0;
    localparam [7:0]  DEF_STOP  = 8'd1;
    localparam [7:0]  DEF_DBITS = 8'd8;

    // 状态
    localparam [5:0]
        S_IDLE      = 6'd0,
        S_STX1      = 6'd1,
        S_CMD       = 6'd2,
        S_LEN_H     = 6'd3,
        S_LEN_L     = 6'd4,
        // SPI
        S_SCFG_RD   = 6'd5,
        // I2C
        S_ICFG_RD   = 6'd6,
        
        // UART
        S_UCFG_RD   = 6'd7,

        // PWM
        S_PCFG_RD   = 6'd8,   // 读� period/pulse
        TX_DATA     = 6'd9,       //发送数据
        PWM_MEASURE = 6'd10;  //频率测量
        

    reg [5:0]  st;
    reg [7:0]  cmd;
    reg [15:0] frame_len, pay_cnt;

    // SPI cfg 临时
    reg [31:0] cfg_clk;
    reg [7:0]  cfg_mode, cfg_bitorder;

    // SPI/UART 发送剩余量
    reg [15:0] sx_left;
    reg [15:0] utx_left;

    // I2C 临时
    reg        i2c_op_read;

    // 哪些状态会消耗 OUT 字节
    wire out_fire = ep2_out_dval;
//    wire rdy_parse =
//        (st==S_CMD) | (st==S_LEN_H) | (st==S_LEN_L) |
//        (st==S_SCFG_RD) | (st==S_SX_STREAM) |
//        (st==S_ICFG_RD) | (st==S_IRW_LOAD) |
//        (st==S_UCFG_RD) | (st==S_UTX_STREAM) |
//        (st==S_PCFG_RD) | (st==S_PEN_RD);

    // 外设握手控制 pop
//    wire sx_can_pop  = (st==S_SX_STREAM)  ? ((sx_left != 16'd0)  && spi_ready)      : 1'b0;
//    wire utx_can_pop = (st==S_UTX_STREAM) ? ((utx_left!= 16'd0)  && (~uart_tx_busy)) : 1'b0;

//    assign ep2_out_rdy =
//          (st==S_SX_STREAM)  ? sx_can_pop :
//          (st==S_UTX_STREAM) ? utx_can_pop :
//          rdy_parse          ? 1'b1 :
//          1'b0;
    //用于控制FIFO的读出
    // 不回包
    assign ep2_in_dval = 1'b0;
    assign ep2_in_data = 8'h00;

reg [7:0] cnt;
reg tx_ready_reg;
    // 主时序
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            st <= S_IDLE;
            cmd <= 8'h00; frame_len <= 16'd0; pay_cnt <= 16'd0;
            tx_ready_reg <= 1'b1;
            restart <= 1'b0;

            // 默认配置
             //spi_mode_o <= DEF_SMODE; //spi_bit_order_o <= DEF_SBITO;
            freq_div <= 32'd1;
            cpol <= 1'b0; cpha <= 1'b0;
             tx_en <= 1'b0; tx_data <= 8'h00;
            cfg_clk <= DEF_SCK; cfg_mode <= DEF_SMODE; cfg_bitorder <= DEF_SBITO;
            sx_left <= 16'd0;

            i2c_mode_o <= 1'b0;
            i2c_wreg_req_o <= 1'b0; i2c_rreg_req_o <= 1'b0;
            i2c_addr_o <= 16'd0; i2c_addr_mode_o <= 1'b0; i2c_wrdata_o <= 8'd0; i2c_device_id_o <= 8'd0;
            i2c_op_read <= 1'b0;

            uart_en_o <= 1'b0; uart_baud_o <= DEF_BAUD; uart_parity_o <= DEF_PARI;
            uart_stopbits_o <= DEF_STOP; uart_databits_o <= DEF_DBITS;
            utx_left <= 16'd0;

            pwm_en_o    <= 1'b0;
            pwm_period_o<= 16'd1;   // 与 pwm_top 的“安全钳位”一致：最小为 1
            pwm_pwidth_o<= 16'd0;

            mode <= 3'd0;
        end else begin
            // 单拍信号清零

            case (st)
            // 帧头
            S_IDLE:   begin     tx_en <=  1'b0;       tx_ready_reg <= 1'b1; restart <= 1'b0; if (out_fire && ep2_out_data==STX0)    st <= S_STX1;           end 
            S_STX1:   if (out_fire && ep2_out_data==STX1) st <= S_CMD;

            // 解析命令 / 长度
            S_CMD:    if (out_fire) begin cmd <= ep2_out_data; st <= S_LEN_H; end
            S_LEN_H:  if (out_fire) begin frame_len[15:8] <= ep2_out_data; st <= S_LEN_L; end
            S_LEN_L:  if (out_fire) begin
                frame_len[7:0] <= ep2_out_data; pay_cnt <= 16'd0;
                case (cmd)
                    // SPI
                    CMD_SPI_CFG : begin mode <= 3'd1; st <= S_SCFG_RD; end
                    CMD_SPI_XFER: begin  restart <= 1'b1; st <= TX_DATA;            sx_left<= {frame_len[15:8], ep2_out_data};    mode <= 3'd1;  end//    mode <= 3'd1; spi_hold_cs<=1'b1; sx_left<= {frame_len[15:8], ep2_out_data}; st <= S_SX_STREAM; end
                    // I2C
                    CMD_I2C_CFG : begin mode <= 3'd2; st <= S_ICFG_RD; end
                    CMD_I2C_RW  : begin  restart <= 1'b1; st <= TX_DATA;            sx_left<= {frame_len[15:8], ep2_out_data};  mode <= 3'd2; end//mode <= 3'd2; st <= S_IRW_LOAD; end
                    // UART
                    CMD_UART_CFG: begin mode <= 3'd3; st <= S_UCFG_RD; end
                    CMD_UART_TX : begin  restart <= 1'b1; st <= TX_DATA;            sx_left<= {frame_len[15:8], ep2_out_data};  mode <= 3'd3;  end//mode <= 3'd3; utx_left<= {frame_len[15:8], ep2_out_data}; st <= S_UTX_STREAM; end
                    // PWM
                    CMD_PWM_CFG : begin mode <= 3'd4; st <= S_PCFG_RD; end
                    CMD_PWM_EN  : begin  restart <= 1'b1; st <= TX_DATA;             end//mode <= 3'd4; st <= S_PEN_RD;  end
                    CMD_PWM_MEASURE:begin st <= PWM_MEASURE; mode <= 3'd5; end
                    default     : begin mode <= 3'd0; st <= S_IDLE; end
                endcase
            end

                TX_DATA: begin
                restart <= 1'b0;

                if (out_fire & tx_ready_reg ) begin                     //外设处于准备好的状态下下进行发送
                    if (sx_left==16'd1) begin
                        tx_data  <= ep2_out_data;
                        tx_en <=  1'b1;
                        st <= S_IDLE;

                        tx_ready_reg <= 1'b0;
                   end
                   else begin 
                       tx_en  <= 1'b1;
                       tx_data  <= ep2_out_data;
                       sx_left      <= sx_left - 16'd1;                                //发送指定长度的数据
                       tx_ready_reg <= 1'b0;
                    end
                end 
                else 
                begin 
                     tx_en <= 1'b0;
                    tx_ready_reg <= tx_ready;
                end 
            end



            // ===== I2C 配置 =====
            S_ICFG_RD: if (out_fire) begin
                i2c_mode_o <= ep2_out_data;
                st <= S_IDLE;
            end

            // ===== SPI 配置 =====
            S_SCFG_RD: if (out_fire) begin
                case (pay_cnt)
                    0: cfg_clk[7:0]    <= ep2_out_data;
                    1: cfg_clk[15:8]   <= ep2_out_data;
                    2: cfg_clk[23:16]  <= ep2_out_data;
                    3: cfg_clk[31:24]  <= ep2_out_data;
                    4: cfg_mode        <= ep2_out_data;
                    5: cfg_bitorder    <= ep2_out_data;
                endcase
                pay_cnt <= pay_cnt + 16'd1;
                if (pay_cnt + 16'd1 == frame_len) begin
                    freq_div <= (cfg_clk==32'd0) ? 8'd0 : cfg_clk[7:0];
                    cpol <= cfg_mode[1];
                    cpha <= cfg_mode[0];
                    //spi_bit_order_o  <= cfg_bitorder;
                    st <= S_IDLE;
                end
            end

           
            // ===== UART 配置 =====
            S_UCFG_RD: if (out_fire) begin
                case (pay_cnt)
                    0: uart_en_o         <= (ep2_out_data!=8'd0);
                    1: uart_baud_o[7:0]  <= ep2_out_data;
                    2: uart_baud_o[15:8] <= ep2_out_data;
                    3: uart_baud_o[23:16]<= ep2_out_data;
                    4: uart_baud_o[31:24]<= ep2_out_data;
                    5: uart_stopbits_o   <= ep2_out_data;
                    6: uart_parity_o     <= ep2_out_data;
                    7: uart_databits_o   <= ep2_out_data;
                endcase
                pay_cnt <= pay_cnt + 16'd1;
                if (pay_cnt + 16'd1 == frame_len) begin
                    if (uart_baud_o==32'd0) uart_baud_o <= DEF_BAUD;
                    st <= S_IDLE;
                end
            end


            // ===== PWM 配置（4 字节：period_L,H,pulse_L,H）=====
            S_PCFG_RD: if (out_fire) begin
                case (pay_cnt)
                    0: pwm_period_o[7:0]  <= ep2_out_data;
                    1: pwm_period_o[15:8] <= ep2_out_data;
                    2: pwm_pwidth_o[7:0]  <= ep2_out_data;
                    3: pwm_pwidth_o[15:8] <= ep2_out_data;
                endcase
                pay_cnt <= pay_cnt + 16'd1;
                if (pay_cnt + 16'd1 == frame_len) begin
                    // 仅配置
                    st <= S_IDLE;
                end
            end
                        //======PWM测量========
            PWM_MEASURE: begin
                st <= S_IDLE;                     //直接回退到IDLE状态
            end
            default: st <= S_IDLE;
            endcase
        end
    end


endmodule
