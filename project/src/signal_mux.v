// signal_mux.v
// 作用：把外设回环到 USB（EP2 IN）
// mode: 0=idle, 1=SPI, 2=I2C, 3=UART, 其它=忽略
module signal_mux(
    input  wire        clk,
    input  wire        rst,

    input uart_ready,
    input spi_ready,

    input  wire [2:0]  mode,            // 来自 cdc_bridge 的当前模式

    // SPI 接收侧
    input  wire        spi_rx_valid,
    input  wire [7:0]  spi_rx_data,

    // UART 接收侧
    input  wire        uart_rx_valid,
    input  wire [7:0]  uart_rx_data,

    // I2C 读完成 + 读到的数据（仅在 rdone 拉高时送出 1 字节）
    input  wire        i2c_read_done_i,
    input  wire        i2c_write_done_i,
    input  wire [7:0]  i2c_rdata_i,
    input  wire [7:0]  i2c_wdata_i,

    //PMW回环数据
    //input  wire [15:0] 

    // 回灌到 EP2 IN
    output reg         ep2_in_dval,
    output reg  [7:0]  ep2_in_data,
    output reg tx_ready,                             //准备向外部发送

    //PWM测量端口接收 
    input measure_end_en,                               //使能信号
    input [23:0] freq,                              //频率
    input [23:0] freq_slow,
    input [31:0] h_time                              //高电平计数器
);

    reg  [3:0] cnt;
    always @(posedge clk)
    begin 
                  if (measure_end_en)
                        cnt <= 4'd0;                    //每次清零
                    else if (&cnt)
                        cnt <= cnt;
                    else
                        cnt <= cnt + 1'b1;
        end 

    always @(*)  begin       //posedge clk or posedge rst) begin
            case (mode)
                3'd3: begin
                    // UART：逐字节回环
                    tx_ready <= uart_ready;
                    ep2_in_dval <= uart_rx_valid;
                    ep2_in_data <= uart_rx_data;
                end
                
                3'd1: begin
                    // SPI：每收到 2字节就回环
                    tx_ready <= spi_ready;
                    ep2_in_dval <= spi_rx_valid;
                    ep2_in_data <= spi_rx_data;
                end

                3'd2: begin
                    // I2C：读完成时回 1 字节
                    tx_ready <= spi_ready;

                    if (i2c_read_done_i) begin              //读操作回
                        ep2_in_dval <= 1'b1;
                        ep2_in_data <= i2c_rdata_i;
                    end
                    else if (i2c_write_done_i)begin         //写操作回
                        ep2_in_dval <= 1'b1;
                        ep2_in_data <= i2c_wdata_i;
                    end
                    else 
                        ep2_in_dval  <= 1'b0;
                end

                3'd4: begin
                    //PWM模式
                    //无回环
                end
                3'd5: begin
                    //频率计数据：测量数据的占空比，频率，高电平时间、低电平时

                    case (cnt)
                        0: begin ep2_in_dval <= 1'b1; ep2_in_data <= freq[7:0]; end
                        1: begin ep2_in_dval <= 1'b1; ep2_in_data <= freq[15:8]; end
                        2: begin ep2_in_dval <= 1'b1; ep2_in_data <= freq[23:16]; end
                        3: begin ep2_in_dval <= 1'b1; ep2_in_data <= freq_slow[7:0]; end
                        4: begin ep2_in_dval <= 1'b1; ep2_in_data <= freq_slow[15:8]; end
                        5: begin ep2_in_dval <= 1'b1; ep2_in_data <= freq_slow[23:16]; end      
                        7: begin ep2_in_dval <= 1'b1; ep2_in_data <= h_time[7:0]; end 
                        8: begin ep2_in_dval <= 1'b1; ep2_in_data <= h_time[15:7]; end   
                        9: begin ep2_in_dval <= 1'b1; ep2_in_data <= h_time[23:16]; end 
                        10: begin ep2_in_dval <= 1'b1; ep2_in_data <= h_time[31:24]; end 
                        default: begin ep2_in_dval <= 1'b0; ep2_in_data <= 8'd0; end
                    endcase
                    
                end
                default: begin
                    // idle / 其它模式不回
                    ep2_in_dval <= 1'b0;
                    ep2_in_data <= 8'h00;
                end
            endcase
    end
endmodule
