module pwm(
    clk,          // 时钟
    reset_n,      // 低电平复位
    pwm_en,              //启动PWM
    period,       // 周期(计数最大+1)
    pulse_width,  // 高电平宽度
    out           // pwm输出
);
    input clk;
    input reset_n;
    input pwm_en;
    input [15:0] period;
    input [15:0] pulse_width;
    output reg out;
    
    reg [15:0] cnt;
    reg [15:0] period_r;
    reg [15:0] pulse_width_r;
    always@(posedge clk or negedge reset_n)begin
        if (!reset_n)begin
            period_r <= 16'd5000;
            pulse_width_r <= 16'd2500;
        end
        else begin
            if (pwm_en)begin
                period_r <= period;
                pulse_width_r <= pulse_width;
            end
        end
    end
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            cnt <= 16'd0;
        else if (pwm_en)begin
            if (cnt < period - 1)
                cnt <= cnt + 1'b1;
            else
                cnt <= 16'd0;
        end
        else        
            cnt <= 16'd0;
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            out <= 1'b0;
        else if (pwm_en)
            out <= (cnt < pulse_width); // 占空比可调
        else 
            out <= 1'b0;
    end
endmodule
