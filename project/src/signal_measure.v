module signal_measure(
    clk,
    rst,
    pulse_in,                    //输入信号
    measure_en,                  //使能测量
    measure_end_en,              //测量结束
    freq,
    freq_slow,
    h_time
);
    input clk;
    input rst;
    input pulse_in;
    input measure_en;

    output reg measure_end_en;
    output reg [23:0] freq;
    output reg [23:0] freq_slow;
    output reg [31:0] h_time;

    localparam IDLE = 1'b0;
    localparam RUN = 1'b1;

    reg state;              
    reg measure_en_r;
    reg [23:0] cnt;                         
    reg [1:0] pulse_buf;

    reg [31:0] h_cnt;           // 添加缺失的声明
    //=============================================================================================
    //=============================================================================================
    always @(posedge clk )           //100ms
    begin 
        if (cnt  == 24'd100_000_00) 
            cnt <= 24'd0;   
        else 
            cnt <= cnt + 1'b1;
    end 

   always @(posedge clk)   pulse_buf <= {pulse_buf[0],pulse_in};

   reg [23:0] pulse_cnt;
   always @(posedge clk)
    begin 
        if (cnt == 24'd100_000_00)
            pulse_cnt <= 24'd0; 
        else if (pulse_buf == 2'b01)
            pulse_cnt <= pulse_cnt +1'b1;
    end  

    always@(posedge clk)
    begin 
      if (cnt == 24'd100_000_00)
            freq <= pulse_cnt;
    end 

    // 测量结束信号
    always @(posedge clk)   measure_end_en <= (cnt == 24'd100_000_00);

    always@(posedge clk)begin
        if (cnt == 24'd100_000_00)
            h_time <= h_cnt;
    end
    //=============================================================================================
    //=============================================================================================
    reg [3:0] pulse_dur;
    always  @(posedge clk)      
    begin 
        if  (pulse_buf == 2'b01)
        begin 
            if (pulse_dur == 4'd9)
                pulse_dur <= 4'd0;
            else
                pulse_dur  <= pulse_dur + 1'b1;
        end 
    end 

    wire slow_check = ((pulse_buf ==  2'b01) && (pulse_dur == 4'd9));

    reg [23:0] sys_cnt;
    always @(posedge clk)
    begin 
            if (slow_check)
                sys_cnt <= 24'h0;
            else 
                sys_cnt <= sys_cnt + 1'b1;
    end 

    always @(posedge clk)
    begin 
        if (slow_check)
            freq_slow <= sys_cnt;
    end 

    //=============================================================================================
    //=============================================================================================
    // 高电平计数器（可选，根据需求保留）
    always @(posedge clk or posedge rst) begin
        if (rst)  
            h_cnt <= 32'h0;
        else if (cnt == 24'd100_000_00)  
            h_cnt <= 32'h0;
        else if (pulse_in)  // 修正了这里的括号
            h_cnt <= h_cnt + 1'b1;
    end 
    //=============================================================================================
    //=============================================================================================

endmodule

//    always @(posedge clk )           //100ms
//    begin 
//        if (cnt  == 24'd100_000_00) 
//           cnt <= 24'd0;   
//        else 
//            cnt <= cnt + 1'b1;
//    end 


//    always @(posedge clk)   pulse_buf <= {pulse_buf[0],pulse_in};

//    reg [31:0] pulse_cnt;
//    always @(posedge clk)
//    begin 
//        if (cnt == 24'd100_000_00)
//            pulse_cnt <= 32'd0; 
//        else if (pulse_buf == 2'b01)
//            pulse_cnt <= pusle_cnt +1'b1;
//    end  

//    always@(posedge clk)
//    begin 
//       if (cnt == 24'd100_000_00)
//            freq <= pulse_cnt;
//    end 

//    always @(posedge clk)   measure_end_en <= (cnt == 24'd100_000_00);

//    reg [31:0] h_cnt;
//    always  @(posedge clk)
//    begin   
//            if (cnt == 24'd100_000_00)  
//                h_cnt <=  20'h0;
//            else if (pulse_in）
//                h_cnt <= h_cnt +  1'b1;
//    end 
//endmodule



//reg [3:0] pulse_dur;
//always  @(posedge clk)      
//begin 
//    if  (pulse_buf == 2'b01)
//    begin 
//        if (pusle_dur == 4'd9)
//            pulse_dur <= 4'd0;
//        else
//            pulse_dur  <= pulse_dur + 1'b1;
//    end 
//end 

//wire slow_check = ((pulse_buf ==  2'b01) && (pulse_dur == 4'd9))


//reg [31:0] sys_cnt;
//always @(posedge clk)
//begin 
//        if (slow_check)
//            sys_cnt <= 32'h0;
//        else 
//            sys_cnt <= sys_cnt + 1'b1;
//end 

//reg [31:0] freq_slow;
//always @(posedge clk)
//begin 
//    if (slow_check)
//        freq_slow <= sys_cnt;
//end 
