
module freq_measurement(
    input wire clk,
    input wire rst_n,
    input wire signal_in,
    input en,
    output reg [31:0] freq
);
    parameter MS = 49_999;             //时钟为50Mhz时，1ms的时间
    reg [31:0] counter;
    reg [31:0] time_window;
    reg window_active;
    reg signal_in_prev;  // 用于检测上升沿的寄存器

    reg en_r;
    always@(posedge clk or negedge rst_n)begin
        if (!rst_n)
            en_r <= 1'b0;
        else
            en_r <= en;
    end
    // 时间窗口计数器
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            time_window <= 32'd0;
            window_active <= 1'b0;
        end else begin
     
            if (time_window < MS) begin // 1ms时间窗口
                time_window <= time_window + 1;
                window_active <= 1'b1;
            end else begin
                // 时间窗口达到1ms后，清零时间窗口计数器，并关闭窗口
                time_window <= 32'd0;
                window_active <= 1'b0;
            end
        end
    end

    // 信号上升沿检测和计数器
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter <= 32'd0;
            freq <= 32'd0;
            signal_in_prev <= 1'b0;
        end else begin
            // 保存上一个时钟周期的信号值
            signal_in_prev <= signal_in;
            
            if (window_active) begin
                // 检测上升沿：当前为高电平，上一个周期为低电平
                if (signal_in && !signal_in_prev) begin
                    counter <= counter + 1;
                end
            end else begin
                // 时间窗口结束，计算频率并重置计数器
                freq <= counter * 1000; // 计算频率
                counter <= 32'd0;
                // 注意：这里不再清零time_window，因为第一个always块已经处理
            end
        end
    end

endmodule