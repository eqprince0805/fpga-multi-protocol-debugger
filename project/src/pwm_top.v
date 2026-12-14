// pwm_top.v
// 极简顶层：直接把外部 period/pulse_width/pwm_en 送进你的 pwm，
// 仅做最小“安全钳位”以避免无效配置导致异常。
module pwm_top (
    clk,
    reset_n,
    pwm_en_i,
    period_i,
    pulse_width_i,
    //pwm_freq,           //PWM频率
    //pwm_duty,           //PWM占空比
    pwm_out
);
    input clk;
    input reset_n;
    input pwm_en_i;
    input [15:0] period_i;
    input [15:0] pulse_width_i;
    output pwm_out;
    // 安全钳位：period==0 -> 1；pulse_width > period -> pulse_width=period
    wire [15:0] period_s = (period_i == 16'd0) ? 16'd1 : period_i;
    wire [15:0] pwidth_s = (pulse_width_i > period_s) ? period_s : pulse_width_i;

    // 直接实例化你的 pwm
    pwm u_pwm (
        .clk         (sys_clk),
        .reset_n     (sys_reset_n),
        .pwm_en      (pwm_en_i),
        .period      (period_s),
        .pulse_width (pwidth_s),
        .out         (pwm_out)
    );

endmodule
