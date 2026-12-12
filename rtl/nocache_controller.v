// nocache_controller.v - Bộ điều khiển truy cập DRAM trực tiếp (Không có Cache)
// Đóng vai trò đường cơ sở (baseline) để đo thời gian xử lý và Speedup của Cache

`timescale 1ns / 1ps
`include "cache_defines.vh"

module nocache_controller #(
    parameter ADDR_WIDTH = `ADDR_WIDTH,
    parameter DATA_WIDTH = `DATA_WIDTH
)(
    input  wire                   clk,
    input  wire                   rst_n,

    // Giao diện CPU (32-bit)
    input  wire                   cpu_req,
    input  wire                   cpu_we,
    input  wire [ADDR_WIDTH-1:0]  cpu_addr,
    input  wire [DATA_WIDTH-1:0]  cpu_wdata,
    output wire [DATA_WIDTH-1:0]  cpu_rdata,
    output wire                   cpu_ready,

    // Giao diện DRAM trực tiếp (32-bit)
    output wire                   mem_req,
    output wire                   mem_we,
    output wire [ADDR_WIDTH-1:0]  mem_addr,
    output wire [DATA_WIDTH-1:0]  mem_wdata,
    input  wire [DATA_WIDTH-1:0]  mem_rdata,
    input  wire                   mem_ready
);

    localparam NC_IDLE     = 1'b0;
    localparam NC_MEM_WAIT = 1'b1;

    reg                   state;
    reg [ADDR_WIDTH-1:0]  latched_addr;
    reg                   latched_we;
    reg [DATA_WIDTH-1:0]  latched_wdata;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= NC_IDLE;
            latched_addr  <= {ADDR_WIDTH{1'b0}};
            latched_we    <= 1'b0;
            latched_wdata <= {DATA_WIDTH{1'b0}};
        end else begin
            case (state)
                NC_IDLE: begin
                    if (cpu_req) begin
                        latched_addr  <= cpu_addr;
                        latched_we    <= cpu_we;
                        latched_wdata <= cpu_wdata;
                        state         <= NC_MEM_WAIT;
                    end
                end

                NC_MEM_WAIT: begin
                    if (mem_ready) begin
                        state <= NC_IDLE;
                    end
                end

                default: state <= NC_IDLE;
            endcase
        end
    end

    // Giao dịch trực tiếp với DRAM: ngắt mem_req ngay khi mem_ready = 1
    assign mem_req   = (state == NC_MEM_WAIT) && (~mem_ready);
    assign mem_we    = latched_we;
    assign mem_addr  = latched_addr;
    assign mem_wdata = latched_wdata;

    // Trả kết quả về CPU ngay chu kỳ mem_ready = 1
    assign cpu_ready = (state == NC_MEM_WAIT) && mem_ready;
    assign cpu_rdata = mem_rdata;

endmodule
