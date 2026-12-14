`timescale 1ns/1ps

module tb_Top();

    // 时钟和复位
    reg CLK_IN;
    reg RESET;
    
    // USB物理接口
    wire usb_dxp_io;
    wire usb_dxn_io;
    reg  usb_rxdp_i;
    reg  usb_rxdn_i;
    wire usb_pullup_en_o;
    wire usb_term_dp_io;
    wire usb_term_dn_io;
    
    // UART通信引脚
    wire UART_TXD;
    reg  UART_RXD;
    wire UART_RTS;
    reg  UART_CTS;
    
    // SPI通信引脚
    wire SPI_CS;
    wire SPI_CLK;
    wire SPI_MOSI;
    reg  SPI_MISO;
    
    // LED指示
    wire LED;
    
    // 内部测试信号
    reg [7:0] usb_rx_data;
    reg usb_rx_valid;
    reg [7:0] usb_tx_data;
    wire usb_tx_ready;
    
    // SPI测试信号
    reg [31:0] spi_clock_rate = 32'd1_000_000;
    reg [7:0] spi_mode = 8'd0;
    reg [7:0] spi_bit_order = 8'd0;
    reg [7:0] spi_data_bits = 8'd8;
    
    // UART测试信号
    reg [31:0] uart_baud_rate = 32'd115200;
    reg [7:0] uart_parity = 8'd0;
    reg [7:0] uart_stop_bits = 8'd1;
    reg [7:0] uart_data_bits = 8'd8;
    
    // 测试控制信号
    reg [7:0] test_phase = 8'd0;
    reg [31:0] test_counter = 32'd0;
    
    // 实例化被测模块
    Top uut (
        .CLK_IN(CLK_IN),
        .LED(LED),
        .usb_dxp_io(usb_dxp_io),
        .usb_dxn_io(usb_dxn_io),
        .usb_rxdp_i(usb_rxdp_i),
        .usb_rxdn_i(usb_rxdn_i),
        .usb_pullup_en_o(usb_pullup_en_o),
        .usb_term_dp_io(usb_term_dp_io),
        .usb_term_dn_io(usb_term_dn_io),
        .UART_TXD(UART_TXD),
        .UART_RXD(UART_RXD),
        .UART_RTS(UART_RTS),
        .UART_CTS(UART_CTS),
        .SPI_CS(SPI_CS),
        .SPI_CLK(SPI_CLK),
        .SPI_MOSI(SPI_MOSI),
        .SPI_MISO(SPI_MISO)
    );
    
    // 时钟生成 - 50MHz
    initial begin
        CLK_IN = 0;
        forever #10 CLK_IN = ~CLK_IN;  // 50MHz时钟
    end
    
    // USB差分信号模拟
    assign usb_dxp_io = 1'bz;
    assign usb_dxn_io = 1'bz;
    
    // 复位生成
    initial begin
        RESET = 1'b1;
        #100 RESET = 1'b0;
    end
    
    // 主测试序列
    initial begin
        // 初始化所有输入
        usb_rxdp_i = 1'b0;
        usb_rxdn_i = 1'b0;
        UART_RXD = 1'b1;  // UART空闲状态
        UART_CTS = 1'b0;  // 允许发送
        SPI_MISO = 1'b0;
        
        // 等待复位完成
        #200;
        
        // 测试阶段1: UART基本通信测试
        test_phase = 8'd1;
        
        // 通过USB配置UART参数
        simulate_usb_uart_config(uart_baud_rate, uart_parity, uart_stop_bits, uart_data_bits);
        #1000;
        
        // 通过USB发送UART数据
        simulate_usb_uart_tx_data(8'h55);  // 发送测试数据0x55
        #5000;
        
        // 模拟UART接收数据
        simulate_uart_rx_data(8'hAA);  // 模拟接收数据0xAA
        #5000;
        
        // 测试阶段2: SPI基本通信测试
        test_phase = 8'd2;
        
        // 通过USB配置SPI参数
        simulate_usb_spi_config(spi_clock_rate, spi_mode, spi_bit_order, spi_data_bits);
        #1000;
        
        // 启用SPI接口
        simulate_usb_spi_enable(1'b1);
        #1000;
        
        // 通过USB发送SPI数据
        simulate_usb_spi_tx_data(8'h12);  // 发送SPI数据0x12
        #5000;
        
        // 模拟SPI从设备响应
        simulate_spi_slave_response(8'h34);  // 模拟SPI从设备返回0x34
        #5000;
        
        // 测试阶段3: 参数修改测试
        test_phase = 8'd3;
        
        // 修改UART参数为9600波特率
        uart_baud_rate = 32'd9600;
        simulate_usb_uart_config(uart_baud_rate, uart_parity, uart_stop_bits, uart_data_bits);
        #1000;
        
        // 修改SPI参数为2MHz时钟
        spi_clock_rate = 32'd2_000_000;
        spi_mode = 8'd3;  // 改为模式3
        simulate_usb_spi_config(spi_clock_rate, spi_mode, spi_bit_order, spi_data_bits);
        #1000;
        
        // 测试阶段4: 混合通信测试
        test_phase = 8'd4;
        
        // 同时进行UART和SPI通信
        simulate_usb_uart_tx_data(8'hDE);
        simulate_usb_spi_tx_data(8'hAD);
        #5000;
        
        simulate_uart_rx_data(8'hBE);
        simulate_spi_slave_response(8'hEF);
        #5000;
        
        // 测试完成
        test_phase = 8'd255;
        #10000;
        $finish;
    end
    
    // 模拟USB配置UART参数的任务
    task simulate_usb_uart_config;
        input [31:0] baud_rate;
        input [7:0] parity;
        input [7:0] stop_bits;
        input [7:0] data_bits;
        begin
            // 这里应该模拟USB控制传输发送UART配置数据
            // 由于USB控制器复杂性，这里简化为直接信号激励
            // 实际应用中需要通过USB协议栈发送SET_LINE_CODING请求
            test_counter = test_counter + 1;
        end
    endtask
    
    // 模拟USB配置SPI参数的任务
    task simulate_usb_spi_config;
        input [31:0] clock_rate;
        input [7:0] mode;
        input [7:0] bit_order;
        input [7:0] data_bits;
        begin
            // 模拟USB控制传输发送SPI配置数据
            // 实际应用中需要通过USB协议栈发送SET_SPI_CODING请求
            test_counter = test_counter + 1;
        end
    endtask
    
    // 模拟USB启用SPI接口的任务
    task simulate_usb_spi_enable;
        input enable;
        begin
            // 模拟USB控制传输启用/禁用SPI
            // 实际应用中需要通过USB协议栈发送SET_CONTROL_SPI_STATE请求
            test_counter = test_counter + 1;
        end
    endtask
    
    // 模拟通过USB发送UART数据的任务
    task simulate_usb_uart_tx_data;
        input [7:0] data;
        begin
            // 模拟USB批量传输发送UART数据到端点2
            // 这里应该通过USB数据端点发送数据
            test_counter = test_counter + 1;
            
            // 监控UART TXD引脚上的数据输出
            // 数据将通过UART_TXD引脚输出
        end
    endtask
    
    // 模拟通过USB发送SPI数据的任务
    task simulate_usb_spi_tx_data;
        input [7:0] data;
        begin
            // 模拟USB批量传输发送SPI数据到端点3
            // 这里应该通过USB数据端点发送数据
            test_counter = test_counter + 1;
            
            // 监控SPI引脚上的数据传输
            // 数据将通过SPI_MOSI引脚输出
        end
    endtask
    
    // 模拟UART接收数据的任务
    task simulate_uart_rx_data;
        input [7:0] data;
        integer i;
        begin
            // 在UART_RXD引脚上模拟UART数据接收
            // 起始位
            UART_RXD = 1'b0;
            #8680;  // 115200波特率的位时间约8.68us
            
            // 数据位 (LSB first)
            for (i = 0; i < 8; i = i + 1) begin
                UART_RXD = data[i];
                #8680;
            end
            
            // 停止位
            UART_RXD = 1'b1;
            #8680;
            
            test_counter = test_counter + 1;
        end
    endtask
    
    // 模拟SPI从设备响应的任务
    task simulate_spi_slave_response;
        input [7:0] data;
        integer i;
        reg spi_clk_prev;
        begin
            // 等待SPI传输开始
            wait(SPI_CS == 1'b0);
            
            // 监控SPI时钟，在时钟边沿输出数据
            spi_clk_prev = SPI_CLK;
            for (i = 0; i < 8; i = i + 1) begin
                // 等待时钟边沿
                @(posedge SPI_CLK or negedge SPI_CLK);
                
                // 在时钟的有效边沿设置MISO数据
                // 根据SPI模式决定数据采样边沿
                if (spi_mode[1] == 1'b0) begin
                    // CPHA=0: 数据在时钟的第一个边沿采样
                    if (SPI_CLK != spi_clk_prev) begin
                        SPI_MISO = data[7-i];  // MSB first
                        spi_clk_prev = SPI_CLK;
                    end
                end else begin
                    // CPHA=1: 数据在时钟的第二个边沿采样
                    if (SPI_CLK != spi_clk_prev) begin
                        #10;  // 小延迟后设置数据
                        SPI_MISO = data[7-i];  // MSB first
                        spi_clk_prev = SPI_CLK;
                    end
                end
                
                // 如果CS变高，提前结束传输
                if (SPI_CS == 1'b1) begin
                    disable simulate_spi_slave_response;
                end
            end
            
            test_counter = test_counter + 1;
        end
    endtask
    
    // UART接收监控
    always @(posedge UART_TXD) begin
        // 监控UART发送活动
        if (test_phase == 8'd1 || test_phase == 8'd4) begin
            // 可以在这里添加UART发送数据的验证逻辑
        end
    end
    
    // SPI活动监控
    always @(negedge SPI_CS) begin
        // SPI传输开始
        if (test_phase == 8'd2 || test_phase == 8'd4) begin
            // 可以在这里添加SPI传输开始的验证逻辑
        end
    end
    
    always @(posedge SPI_CS) begin
        // SPI传输结束
        if (test_phase == 8'd2 || test_phase == 8'd4) begin
            // 可以在这里添加SPI传输结束的验证逻辑
        end
    end
    
    // SPI时钟监控
    always @(posedge SPI_CLK or negedge SPI_CLK) begin
        // SPI时钟活动
        if (SPI_CS == 1'b0 && (test_phase == 8'd2 || test_phase == 8'd4)) begin
            // 可以在这里监控SPI数据传输
            // 在时钟边沿检查MOSI数据或设置MISO数据
        end
    end
    
    // 测试超时保护
    initial begin
        #1000000;  // 1ms超时
        $display("Test timeout!");
        $finish;
    end
    
    // 信号转储用于波形查看
    initial begin
        $dumpfile("tb_Top.vcd");
        $dumpvars(0, tb_Top);
    end
    
endmodule