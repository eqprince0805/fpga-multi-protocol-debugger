module digital_signal_measurement_top(
    input wire clk,
    input wire rst_n,
    input wire signal_in,
    input signal_measure_en,            //使能端
    output wire [31:0] freq,
    output wire [31:0] high_time,
    output wire [31:0] low_time,
    output wire [31:0] duty_cycle
);

    // 频率测量模块实例化
    freq_measurement #(.MS(99999)) freq_meas_inst (
        .clk(clk),
        .rst_n(rst_n),
        
        .signal_in(signal_in),
        .freq(freq)
    );

    // 占空比测量模块实例化
    duty_cycle_measurement duty_cycle_meas_inst (
        .clk(clk),
        .rst_n(rst_n),
        .signal_in(signal_in),
        .high_time(high_time),
        .low_time(low_time),
        .duty_cycle(duty_cycle)
    );

endmodule