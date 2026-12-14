// Top.v — USB 转 UART/SPI/I2C 桥接（含回环: 由 signal_mux 回灌 EP2 IN）

module Top #(
    parameter LB_INTERNAL_WIRE = 1'b1,
    parameter LB_SELFTEST      = 1'b0
)(
    input      CLK_IN,
    output reg LED,

    // USB 物理引脚
    inout      usb_dxp_io,
    inout      usb_dxn_io,
    input      usb_rxdp_i,
    input      usb_rxdn_i,
    output     usb_pullup_en_o,
    inout      usb_term_dp_io,
    inout      usb_term_dn_io,

    // SPI 引脚
    output     FLASH_CS_N,
    output     FLASH_SCK,
    output     FLASH_MOSI,
    input      FLASH_MISO,

    // I2C 引脚
    output     I2C_SCL,
    inout      I2C_SDA,

    output pwm_out,

    //测量输入引脚
    input pulse_in
);
    GSR GSR(.GSRI(1'b1));

    // ================= 系统时钟/复位 =================
    wire RESET;
    wire pll_locked;
    wire fclk_480M;
    wire PHY_CLKOUT;

    wire CLK24M;
    Gowin_PLL_24 u_pll24(.clkout0(CLK24M), .clkin(CLK_IN));
    Gowin_PLL    u_pll (.lock(pll_locked), .clkout0(fclk_480M), .clkout1(PHY_CLKOUT), .clkin(CLK24M));
    assign RESET = ~pll_locked;

    // ================= 心跳灯 =================
    reg [31:0] led_cnt;
    always @(posedge PHY_CLKOUT or posedge RESET) begin
        if (RESET) begin
            led_cnt <= 32'd0;
            LED     <= 1'b0;
        end else begin
            if (led_cnt < 31'd6000000-1) led_cnt <= led_cnt + 1'd1;
            else begin
                led_cnt <= 32'd0;
                LED     <= ~LED;
            end
        end
    end


    wire [1:0]  PHY_XCVRSELECT      ;
    wire        PHY_TERMSELECT      ;
    wire [1:0]  PHY_OPMODE          ;
    wire [1:0]  PHY_LINESTATE       ;
    wire        PHY_TXVALID         ;
    wire        PHY_TXREADY         ;
    wire        PHY_RXVALID         ;
    wire        PHY_RXACTIVE        ;
    wire        PHY_RXERROR         ;
    wire [7:0]  PHY_DATAIN          ;
    wire [7:0]  PHY_DATAOUT         ;
    wire        PHY_CLKOUT          ;
    wire [15:0] DESCROM_RADDR       ;
    wire [ 7:0] DESC_INDEX          ;
    wire [ 7:0] DESC_TYPE           ;
    wire [ 7:0] DESCROM_RDAT        ;
    wire [15:0] DESC_DEV_ADDR       ;
    wire [15:0] DESC_DEV_LEN        ;
    wire [15:0] DESC_QUAL_ADDR      ;
    wire [15:0] DESC_QUAL_LEN       ;
    wire [15:0] DESC_FSCFG_ADDR     ;
    wire [15:0] DESC_FSCFG_LEN      ;
    wire [15:0] DESC_HSCFG_ADDR     ;
    wire [15:0] DESC_HSCFG_LEN      ;
    wire [15:0] DESC_OSCFG_ADDR     ;
    wire [15:0] DESC_HIDRPT_ADDR    ;
    wire [15:0] DESC_HIDRPT_LEN     ;
    wire [15:0] DESC_BOS_ADDR       ;
    wire [15:0] DESC_BOS_LEN        ;
    wire [15:0] DESC_STRLANG_ADDR   ;
    wire [15:0] DESC_STRVENDOR_ADDR ;
    wire [15:0] DESC_STRVENDOR_LEN  ;
    wire [15:0] DESC_STRPRODUCT_ADDR;
    wire [15:0] DESC_STRPRODUCT_LEN ;
    wire [15:0] DESC_STRSERIAL_ADDR ;
    wire [15:0] DESC_STRSERIAL_LEN  ;
    wire        DESCROM_HAVE_STRINGS;
    // ================= USB 汇流 ================
    wire [7:0]  usb_txdat;
    wire [11:0] usb_txdat_len;
    wire        usb_txcork;
    wire        usb_txpop;
    wire        usb_txact;
    wire [7:0]  usb_rxdat;
    wire        usb_rxval;
    wire        usb_rxpktval;
    wire        usb_rxact;
    wire        usb_rxrdy;
    wire [3:0]  endpt_sel;
    wire        setup_active;
    // EP2 IN/OUT（与 usb_fifo 对接）
    wire        ep2_rx_dval;
    wire [7:0]  ep2_rx_data;

    // 由 mux 回灌到 EP2 IN
    wire        mux_ep2_in_dval;
    wire [7:0]  mux_ep2_in_data;

    // USB 控制状态
    wire        usb_busreset;
    wire [7:0]  PHY_DATAOUT, PHY_DATAIN;
    wire        PHY_TXVALID, PHY_TXREADY;
    wire        PHY_RXACTIVE, PHY_RXVALID, PHY_RXERROR;
    wire [1:0]  PHY_LINESTATE, PHY_OPMODE, PHY_XCVRSELECT;
    wire        PHY_TERMSELECT, PHY_RESET;

    // ================ USB FIFO =================
    wire        ep_usb_rxrdy;
    wire        ep_usb_txcork;
    wire [11:0] ep_usb_txlen;
    wire [7:0]  ep_usb_txdat;
    wire        usb_txpktfin;
    wire        usb_highspeed, usb_suspend, usb_online, usb_sof;

    usb_fifo usb_fifo (
        .i_clk          (PHY_CLKOUT),
        .i_reset        (usb_busreset),

        .i_usb_endpt    (endpt_sel),
        .i_usb_rxact    (usb_rxact),
        .i_usb_rxval    (usb_rxval),
        .i_usb_rxpktval (usb_rxpktval),
        .i_usb_rxdat    (usb_rxdat),
        .o_usb_rxrdy    (ep_usb_rxrdy),

        .i_usb_txact    (usb_txact),
        .i_usb_txpop    (usb_txpop),
        .i_usb_txpktfin (usb_txpktfin),
        .o_usb_txcork   (ep_usb_txcork),
        .o_usb_txlen    (ep_usb_txlen),
        .o_usb_txdat    (ep_usb_txdat),

        // EP2 IN 接 mux（回环数据源）
        .i_ep2_tx_clk   (PHY_CLKOUT),
        .i_ep2_tx_max   (12'd64),
        .i_ep2_tx_dval  (mux_ep2_in_dval),
        .i_ep2_tx_data  (mux_ep2_in_data),

        // EP2 OUT → cdc_bridge
        .i_ep2_rx_clk   (PHY_CLKOUT),
        .i_ep2_rx_rdy   (br_ep2_rx_rdy), // 由 cdc_bridge 回压
        .o_ep2_rx_dval  (ep2_rx_dval),
        .o_ep2_rx_data  (ep2_rx_data)
    );

    assign usb_rxrdy     = ep_usb_rxrdy;
    assign usb_txcork    = ep_usb_txcork;
    assign usb_txdat     = ep_usb_txdat;
    assign usb_txdat_len = ep_usb_txlen;


    //======USB Device descriptor Demo
usb_desc
#(

     .VENDORID    (16'h33AA)
    ,.PRODUCTID   (16'h0000)
    ,.VERSIONBCD  (16'h0100)
    ,.HSSUPPORT   (1       )
    ,.SELFPOWERED (1       )
)
u_usb_desc (
     .CLK                    (PHY_CLKOUT          )
    ,.RESET                  (RESET               )
    ,.i_pid                  (16'd0               )
    ,.i_vid                  (16'd0               )
    ,.i_descrom_raddr        (DESCROM_RADDR       )
    ,.o_descrom_rdat         (DESCROM_RDAT        )
    ,.o_desc_dev_addr        (DESC_DEV_ADDR       )
    ,.o_desc_dev_len         (DESC_DEV_LEN        )
    ,.o_desc_qual_addr       (DESC_QUAL_ADDR      )
    ,.o_desc_qual_len        (DESC_QUAL_LEN       )
    ,.o_desc_fscfg_addr      (DESC_FSCFG_ADDR     )
    ,.o_desc_fscfg_len       (DESC_FSCFG_LEN      )
    ,.o_desc_hscfg_addr      (DESC_HSCFG_ADDR     )
    ,.o_desc_hscfg_len       (DESC_HSCFG_LEN      )
    ,.o_desc_oscfg_addr      (DESC_OSCFG_ADDR     )
    ,.o_desc_strlang_addr    (DESC_STRLANG_ADDR   )
    ,.o_desc_strvendor_addr  (DESC_STRVENDOR_ADDR )
    ,.o_desc_strvendor_len   (DESC_STRVENDOR_LEN  )
    ,.o_desc_strproduct_addr (DESC_STRPRODUCT_ADDR)
    ,.o_desc_strproduct_len  (DESC_STRPRODUCT_LEN )
    ,.o_desc_strserial_addr  (DESC_STRSERIAL_ADDR )
    ,.o_desc_strserial_len   (DESC_STRSERIAL_LEN  )
    ,.o_descrom_have_strings (DESCROM_HAVE_STRINGS)
);
   //==============================================================
//======Device Controller
USB_Device_Controller_Top u_usb_device_controller_top (
     .clk_i                 (PHY_CLKOUT          )
    ,.reset_i               (RESET               )
    ,.usbrst_o              (usb_busreset        )
    ,.highspeed_o           (usb_highspeed       )
    ,.suspend_o             (usb_suspend         )
    ,.online_o              (usb_online          )
    ,.txdat_i               (usb_txdat           )
    ,.txval_i               (endpt0_send&(endpt_sel==ENDPT_UART_CONFIG))
    ,.txdat_len_i           (usb_txdat_len       )
    ,.txcork_i              (usb_txcork          )
    ,.txiso_pid_i           (4'b0011             )
    ,.txpop_o               (usb_txpop           )
    ,.txact_o               (usb_txact           )
    ,.txpktfin_o            (usb_txpktfin        )
    ,.rxdat_o               (usb_rxdat           )
    ,.rxval_o               (usb_rxval           )
    ,.rxact_o               (usb_rxact           )
    ,.rxrdy_i               (usb_rxrdy           )
    ,.rxpktval_o            (usb_rxpktval        )
    ,.setup_o               (setup_active        )
    ,.endpt_o               (endpt_sel           )
    ,.sof_o                 (usb_sof             )
    ,.inf_alter_i           (inf_alter_i         )
    ,.inf_alter_o           (inf_alter_o         )
    ,.inf_sel_o             (inf_sel_o           )
    ,.inf_set_o             (inf_set_o           )
    ,.descrom_rdata_i       (DESCROM_RDAT        )
    ,.descrom_raddr_o       (DESCROM_RADDR       )
    ,.desc_index_o          (DESC_INDEX          )
    ,.desc_type_o           (DESC_TYPE           )
    ,.desc_dev_addr_i       (DESC_DEV_ADDR       )
    ,.desc_dev_len_i        (DESC_DEV_LEN        )
    ,.desc_qual_addr_i      (DESC_QUAL_ADDR      )
    ,.desc_qual_len_i       (DESC_QUAL_LEN       )
    ,.desc_fscfg_addr_i     (DESC_FSCFG_ADDR     )
    ,.desc_fscfg_len_i      (DESC_FSCFG_LEN      )
    ,.desc_hscfg_addr_i     (DESC_HSCFG_ADDR     )
    ,.desc_hscfg_len_i      (DESC_HSCFG_LEN      )
    ,.desc_oscfg_addr_i     (DESC_OSCFG_ADDR     )
    ,.desc_hidrpt_addr_i    (16'd0               )//DESC_HIDRPT_ADDR
    ,.desc_hidrpt_len_i     (16'd0               )//DESC_HIDRPT_LEN
    ,.desc_bos_addr_i       (16'd0               )//DESC_BOS_ADDR
    ,.desc_bos_len_i        (16'd0               )//DESC_BOS_LEN
    ,.desc_strlang_addr_i   (DESC_STRLANG_ADDR   )
    ,.desc_strvendor_addr_i (DESC_STRVENDOR_ADDR )
    ,.desc_strvendor_len_i  (DESC_STRVENDOR_LEN  )
    ,.desc_strproduct_addr_i(DESC_STRPRODUCT_ADDR)
    ,.desc_strproduct_len_i (DESC_STRPRODUCT_LEN )
    ,.desc_strserial_addr_i (DESC_STRSERIAL_ADDR )
    ,.desc_strserial_len_i  (DESC_STRSERIAL_LEN  )
    ,.desc_have_strings_i   (DESCROM_HAVE_STRINGS)
    
    ,.utmi_dataout_o        (PHY_DATAOUT       )
    ,.utmi_txvalid_o        (PHY_TXVALID       )
    ,.utmi_txready_i        (PHY_TXREADY       )
    ,.utmi_datain_i         (PHY_DATAIN        )
    ,.utmi_rxactive_i       (PHY_RXACTIVE      )
    ,.utmi_rxvalid_i        (PHY_RXVALID       )
    ,.utmi_rxerror_i        (PHY_RXERROR       )
    ,.utmi_linestate_i      (PHY_LINESTATE     )
    ,.utmi_opmode_o         (PHY_OPMODE        )
    ,.utmi_xcvrselect_o     (PHY_XCVRSELECT    )
    ,.utmi_termselect_o     (PHY_TERMSELECT    )
    ,.utmi_reset_o          (PHY_RESET         )
);

    // ================ SoftPHY =================
    USB2_0_SoftPHY_Top u_softphy (
        .clk_i             (PHY_CLKOUT),
        .rst_i             (PHY_RESET),
        .fclk_i            (fclk_480M),
        .pll_locked_i      (pll_locked),

        .utmi_data_out_i   (PHY_DATAOUT),
        .utmi_txvalid_i    (PHY_TXVALID),
        .utmi_op_mode_i    (PHY_OPMODE),
        .utmi_xcvrselect_i (PHY_XCVRSELECT),
        .utmi_termselect_i (PHY_TERMSELECT),
        .utmi_data_in_o    (PHY_DATAIN),
        .utmi_txready_o    (PHY_TXREADY),
        .utmi_rxvalid_o    (PHY_RXVALID),
        .utmi_rxactive_o   (PHY_RXACTIVE),
        .utmi_rxerror_o    ( ),
        .utmi_linestate_o  (PHY_LINESTATE),

        .usb_dxp_io        (usb_dxp_io),
        .usb_dxn_io        (usb_dxn_io),
        .usb_rxdp_i        (usb_rxdp_i),
        .usb_rxdn_i        (usb_rxdn_i),
        .usb_pullup_en_o   (usb_pullup_en_o),
        .usb_term_dp_io    (usb_term_dp_io),
        .usb_term_dn_io    (usb_term_dn_io)
    );

    // ================ UART 内核 =================
    // 内部回环（测试）：按需切外部
    wire        uart_txd, uart_rxd;
    wire [15:0] uart_tx_data;
    wire        uart_tx_data_val;
    wire        uart_tx_busy;
    wire [15:0] uart_rx_data;
    wire        uart_rx_data_val;
    wire  tx_ready;
    assign uart_rxd = uart_txd;

    // 来自 cdc_bridge 的 TX 字节（8 → 16bit）
    wire [7:0] br_uart_tx_data;
    wire       br_uart_tx_val;
    assign uart_tx_data     = {8'd0, br_uart_tx_data};
    assign uart_tx_data_val = br_uart_tx_val;

    // 运行时 UART 参数
    wire        br_uart_en;
    wire [31:0] br_uart_baud;
    wire [7:0]  br_uart_parity;
    wire [7:0]  br_uart_stopbits;
    wire [7:0]  br_uart_databits;
    wire tx_en;
    wire [7:0] tx_data;       

    wire cpol;
    wire cpha;
    wire [31:0] freq_div;
    reg [9:0] cnt;
always @(posedge  PHY_CLKOUT)  cnt <= cnt + 1'b1;

    UART u_UART (
        .CLK         (PHY_CLKOUT),
        .RST         (RESET),
        .UART_TXD    (uart_txd),
        .UART_RXD    (uart_rxd),
        .BAUD_RATE   (br_uart_baud),
        .PARITY_BIT  (br_uart_parity),
        .STOP_BIT    (br_uart_stopbits),
        .DATA_BITS   (br_uart_databits),
        .TX_DATA     ({8'h0,tx_data}),
        .TX_DATA_VAL (tx_en),
        .TX_BUSY     (uart_tx_busy),
        .RX_DATA     (uart_rx_data),
        .RX_DATA_VAL (uart_rx_data_val)
    );

    // ================ SPI 主机 =================
    wire        br_start;
    wire [7:0]  br_spi_tx_byte;
    wire        br_spi_busy;
    wire        br_spi_rx_valid;
    wire [7:0]  br_spi_rx_byte;
    wire        br_spi_hold_cs;
    wire [31:0] br_spi_freq_div;
    wire [7:0]  br_spi_mode;
    wire [7:0]  br_spi_bitorder;
    //测试用
    wire spi_data_out;
    wire spi_data_in;
    assign spi_data_in = spi_data_out;              //回环数据


    spi_drive #(.data_length(8)) spi_drive(
      .clk(PHY_CLKOUT),                     // 系统时钟
      .reset_n(~RESET),                 // 异步复位信号
      .start(tx_en),                  // 启动传送
      .cpol(cpol),                    // clock polarity mode
      .cpha(cpha),                    // clock phase mode
      .freq_div(freq_div[7:0]),          // 频率分频系数 (SCLK = clk / (2*(freq_div+1)))
      .miso(spi_data_in),                    // master in slave out
      .sclk(FLASH_SCK),                // spi clock
      .ss_n(FLASH_CS_N),                // slave select
      .mosi(spi_data_out),                // master out slave in
      .busy(br_spi_busy),                // master busy signal
      .tx(tx_data),    // data to transmit
      .rx(br_spi_rx_byte)  // data received
    );
    // ================ I2C 控制器 =================
    wire        br_i2c_mode;
    wire        br_i2c_wreg_req;
    wire        br_i2c_rreg_req;
    wire [15:0] br_i2c_addr;
    wire        br_i2c_addr_mode;
    wire [7:0]  br_i2c_wrdata;
    wire [7:0]  br_i2c_devid;
    wire [7:0]  br_i2c_rddata;
    wire        br_read_done;
    wire        br_write_done;
    wire        br_i2c_ack;

    i2c_control u_i2c (
        .clk         (PHY_CLKOUT),
        .reset_n     (~RESET),
        .mode        (br_i2c_mode),
        .wreg_req    (tx_en),
        .rreg_req    (br_i2c_rreg_req),
        .addr        (br_i2c_addr),
        .addr_mode   (br_i2c_addr_mode),
        .wrdata      (tx_data),
        .rddata      (br_i2c_rddata),
        .device_id   (br_i2c_devid),
        .read_done   (br_read_done),
        .write_done  (br_write_done),
        .ack         (br_i2c_ack),
        .i2c_sclk    (I2C_SCL),
        .i2c_sdat    (I2C_SDA)
    );

    // ================ CDC ↔ 桥（精简版，无回包） ================
    wire        br_ep2_rx_rdy;
    wire [2:0]  mode;  // 桥输出：当前模式
    wire        br_pwm_en;
    wire [15:0] br_pwm_period, br_pwm_pwidth;
    wire        restart;
    
    //***************频率计****************//

    cdc_bridge u_cdc_bridge (
        .clk              (PHY_CLKOUT),
        .rst              (RESET),
        .tx_ready(tx_ready),

        .ep2_out_dval     (ep2_rx_dval),
        .ep2_out_data     (ep2_rx_data),
        .ep2_out_rdy      (br_ep2_rx_rdy),

        // UART
        .uart_en_o        (br_uart_en),
        .uart_baud_o      (br_uart_baud),
        .uart_parity_o    (br_uart_parity),
        .uart_stopbits_o  (br_uart_stopbits),
        .uart_databits_o  (br_uart_databits),
//        .uart_tx_data     (br_uart_tx_data),
//        .uart_tx_val      (br_uart_tx_val),
//        .uart_tx_busy     (uart_tx_busy),

        // SPI
//        .start     (br_start),
//        .spi_tx_byte      (br_spi_tx_byte),
//        .spi_ready        (br_spi_ready),
        //.spi_hold_cs      (br_spi_hold_cs),
        .freq_div (br_spi_freq_div),
        .cpol   (cpol),
        .cpha   (cpha),

        // I2C（无回包）
        .i2c_mode_o       (br_i2c_mode),
        .i2c_wreg_req_o   (br_i2c_wreg_req),
        .i2c_rreg_req_o   (br_i2c_rreg_req),
        .i2c_addr_o       (br_i2c_addr),
        .i2c_addr_mode_o  (br_i2c_addr_mode),
        .i2c_wrdata_o     (br_i2c_wrdata),
        .i2c_device_id_o  (br_i2c_devid),
        .read_done_i      (br_read_done),
        .write_done_i     (br_write_done),

        // PWM
        .pwm_en_o         (br_pwm_en),
        .pwm_period_o     (br_pwm_period),
        .pwm_pwidth_o     (br_pwm_pwidth),

        // 模式输出
        .mode             (mode),
        .tx_en(tx_en),
        .tx_data(tx_data),
        .restart(restart)
    );

    
    // ================ 回环多路复用（送 EP2 IN） ================
    signal_mux u_signal_mux (
        .clk             (PHY_CLKOUT),
        .rst             (RESET),

        .mode            (5),

        .spi_rx_valid    (br_spi_rx_valid),
        .spi_rx_data     (br_spi_rx_byte),
        .spi_ready  (~br_spi_busy),

        .uart_rx_valid   (uart_rx_data_val),
        .uart_rx_data    (uart_rx_data[7:0]),
        .uart_ready(~uart_tx_busy),

        .i2c_read_done_i (br_read_done),
        .i2c_rdata_i     (br_i2c_rddata),
        .i2c_wdata_i     (br_i2c_wrdata),
        .i2c_write_done_i(br_write_done),
        //.spi_ready  (),

        .ep2_in_dval     (mux_ep2_in_dval),
        .ep2_in_data     (mux_ep2_in_data),
        //.eee_readyy(tx_ready)
        .tx_ready(tx_ready),

        //PWM测量
        .measure_end_en(measure_end_en),
        .freq(freq),
        .freq_slow(freq_slow),
        .h_time(h_time)
    );
    //PWM部分
    pwm_top pwm_top(
        .clk(PHY_CLKOUT),
        .reset_n(~RESET),
        .pwm_en_i(br_pwm_en),
        .period_i(br_pwm_period),
        .pulse_width_i(br_pwm_pwidth),
        .pwm_out(pwm_out)
    );

    wire measure_end_en;
    wire [23:0] freq;
    wire [23:0] freq_slow;
    wire [31:0]  h_time;
    signal_measure signal_measure(
        .clk(PHY_CLKOUT),
        .rst(RESET),
        .pulse_in(pulse_test),                    //输入信号
        .measure_en(tx_en),                  //使能测量
        .measure_end_en(measure_end_en),              //测量结束
        .freq(freq),
        .freq_slow(freq_slow),
        .h_time(h_time)
    );

//************频率计测试示例*************//
    reg [19:0]  cct;
    reg pulse_test;
    always @(posedge PHY_CLKOUT)    
    begin 
        if (cct == 20'd200_000)
            cct <= 0;
        else 
            cct <= cct+1'b1;
    end 

    always @(posedge PHY_CLKOUT)
    begin 
        if (cct == 20'd1000000)
            pulse_test <= ~pulse_test;
        else if (cct == 20'd200_000)
            pulse_test <= ~pulse_test;
    end 
//************频率计测试示例*************//

endmodule