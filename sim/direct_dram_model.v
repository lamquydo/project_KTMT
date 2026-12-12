// direct_dram_model.v - Mô hình DRAM 32-bit truy cập trực tiếp (256KB, đồng bộ trễ với main_memory_model)

`timescale 1ns / 1ps
`include "../rtl/cache_defines.vh"

module direct_dram_model #(
    parameter LATENCY_CYCLES = 6,
    parameter MEM_WORDS      = 65536  // 65536 từ x 4B = 256 KB
)(
    input  wire                    clk,
    input  wire                    rst_n,

    input  wire                    mem_req,
    input  wire                    mem_we,
    input  wire [`ADDR_WIDTH-1:0]  mem_addr,
    input  wire [`DATA_WIDTH-1:0]  mem_wdata,
    output reg  [`DATA_WIDTH-1:0]  mem_rdata,
    output reg                     mem_ready
);

    reg [`DATA_WIDTH-1:0] mem_storage [0:MEM_WORDS-1];

    reg [7:0]             latency_counter;
    reg                   busy;
    reg                   latched_we;
    reg [15:0]            latched_word_idx;
    reg [`DATA_WIDTH-1:0] latched_wdata;

    // Bỏ 2 bit byte offset, lấy 16 bit chỉ số Word trong không gian 256 KB
    wire [15:0] word_idx = mem_addr[17:2];

    integer i;
    initial begin
        for (i = 0; i < MEM_WORDS; i = i + 1) begin
            mem_storage[i] = 32'h1000_0000 | (i * 4);
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            latency_counter  <= 8'd0;
            busy             <= 1'b0;
            latched_we       <= 1'b0;
            latched_word_idx <= 16'd0;
            latched_wdata    <= {`DATA_WIDTH{1'b0}};
            mem_ready        <= 1'b0;
            mem_rdata        <= {`DATA_WIDTH{1'b0}};
        end else begin
            mem_ready <= 1'b0;

            if (!busy) begin
                if (mem_req && !mem_ready) begin
                    busy             <= 1'b1;
                    latency_counter  <= 8'd1;
                    latched_we       <= mem_we;
                    latched_word_idx <= word_idx;
                    latched_wdata    <= mem_wdata;
                end
            end else begin
                if (latency_counter < LATENCY_CYCLES) begin
                    latency_counter <= latency_counter + 1'b1;
                end else begin
                    busy            <= 1'b0;
                    mem_ready       <= 1'b1;
                    latency_counter <= 8'd0;

                    if (latched_we) begin
                        mem_storage[latched_word_idx] <= latched_wdata;
                    end else begin
                        mem_rdata <= mem_storage[latched_word_idx];
                    end
                end
            end
        end
    end

endmodule
