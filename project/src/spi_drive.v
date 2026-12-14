module spi_drive #(
  parameter data_length = 16      // data length in bits
)(
  input  clk,                     // 系统时钟
  input  reset_n,                 // 异步复位信号
  input  start,                  // 启动传送
  input  cpol,                    // clock polarity mode
  input  cpha,                    // clock phase mode
  input  [7:0] freq_div,          // 频率分频系数 (SCLK = clk / (2*(freq_div+1)))
  input  miso,                    // master in slave out
  output reg sclk,                // spi clock
  output reg ss_n,                // slave select
  output reg mosi,                // master out slave in
  output reg busy,                // master busy signal
  input  [data_length-1:0] tx,    // data to transmit
  output reg [data_length-1:0] rx  // data received
);

  // state machine
  localparam init    = 1'b0;
  localparam execute = 1'b1;
  
  reg state;
  reg receive_transmit;                    // '1' for tx, '0' for rx
  reg [7:0] clk_toggles;                  // clock toggle counter
  reg [7:0] last_bit;                     // last bit indicator
  reg [data_length-1:0] rxBuffer;         // receive data buffer
  reg [data_length-1:0] txBuffer;         // transmit data buffer
  
  // 频率控制相关信号
  reg [7:0] clk_counter;                  // 时钟分频计数器
  reg sclk_enable;                        // SCLK 使能信号
  
  // 频率分频逻辑
  always @(negedge clk or negedge reset_n) begin
    if (!reset_n) begin
      clk_counter <= 8'd0;
      sclk_enable <= 1'b0;
    end else begin
      if (state == execute && !ss_n) begin
        if (clk_counter >= freq_div) begin
          clk_counter <= 8'd0;
          sclk_enable <= 1'b1;
        end else begin
          clk_counter <= clk_counter + 1'b1;
          sclk_enable <= 1'b0;
        end
      end else begin
        clk_counter <= 8'd0;
        sclk_enable <= 1'b0;
      end
    end
  end

always @(negedge clk or negedge reset_n) begin
  if (!reset_n) begin        // reset everything
    busy <= 1'b1;
    ss_n <= 1'b1;
    mosi <= 1'bz;
    rx <= 0;
    state <= init;
    sclk <= 1'b0;
  end else begin
    case (state)
      init: begin           // bus is idle
        busy <= 1'b0;
        ss_n <= 1'b1;
        mosi <= 1'bz;
        sclk <= cpol;       // 设置初始SCLK电平
        
        if (start) begin        // initiate communication
          busy <= 1'b1;          // busy feedback
          sclk <= cpol;          // set spi clock polarity
          receive_transmit <= ~cpha; // set spi clock phase
          txBuffer <= tx;        // put data to buffer to transmit
          clk_toggles <= 0;      // initiate clock toggle counter
          last_bit <= data_length * 2 + cpha - 1; // set last rx data bit
          state <= execute;
        end else begin
          state <= init;
        end
      end
      
      execute: begin
        busy <= 1'b1;
        ss_n <= 1'b0;                       // pull the slave select signal down
        
        // 只有在频率分频计数器达到设定值时才进行SCLK切换和数据操作
        if (sclk_enable) begin
          receive_transmit <= ~receive_transmit; // change receive transmit mode
          
          // counter
          if (clk_toggles == data_length * 2 + 1) begin
            clk_toggles <= 0;                // reset counter
          end else begin
            clk_toggles <= clk_toggles + 1;  // increment counter
          end
            
          // toggle sclk
          if (clk_toggles <= data_length * 2 && ss_n == 1'b0) begin
            sclk <= ~sclk;                   // toggle spi clock
          end
            
          // receive miso bit
          if (receive_transmit == 1'b0 && clk_toggles < last_bit + 1 && ss_n == 1'b0) begin
            rxBuffer <= {rxBuffer[data_length-2:0], miso};
          end
            
          // transmit mosi bit
          if (receive_transmit == 1'b1 && clk_toggles < last_bit) begin
            mosi <= txBuffer[data_length-1];
            txBuffer <= {txBuffer[data_length-2:0], 1'b0};
          end
            
          // Finish/ resume the communication
          if (clk_toggles == data_length * 2 + 1) begin
            busy <= 1'b0;
            ss_n <= 1'b1;
            mosi <= 1'bz;
            rx <= rxBuffer;
            state <= init;
          end else begin
            state <= execute;
          end
        end
      end
      
      default: state <= init;
    endcase
  end
end

endmodule