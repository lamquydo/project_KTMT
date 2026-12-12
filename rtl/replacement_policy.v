// replacement_policy.v - Khối chọn Victim Way tham số hóa 4 thuật toán thay thế
// POLICY = 0: True LRU (1-bit/Set)
// POLICY = 1: FIFO (1-bit/Set)
// POLICY = 2: Random (LFSR 16-bit dùng chung)
// POLICY = 3: LFU (bộ đếm bão hòa 4-bit/Way + True LRU phá hòa)

`timescale 1ns / 1ps
`include "cache_defines.vh"

module replacement_policy #(
    parameter NUM_SETS    = `NUM_SETS,
    parameter INDEX_WIDTH = `INDEX_WIDTH,
    parameter POLICY      = 0
)(
    input  wire                   clk,
    input  wire                   rst_n,

    input  wire [INDEX_WIDTH-1:0] index,
    input  wire                   valid0,
    input  wire                   valid1,

    input  wire                   hit_update,    // Bật = 1 khi Hit tại COMPARE_TAG
    input  wire                   refill_update, // Bật = 1 khi Refill tại REFILL_UPDATE
    input  wire                   access_way,    // Way vừa truy cập (0 hoặc 1)

    output wire                   lru_bit,
    output reg                    victim_way
);

    // 1. Trạng thái True LRU (128 bit)
    reg lru_mem [0:NUM_SETS-1];

    // 2. Trạng thái FIFO (128 bit - con trỏ Way nạp vào sớm nhất)
    reg fifo_ptr [0:NUM_SETS-1];

    // 3. Trạng thái Random (16-bit LFSR cực đại: x^16 + x^14 + x^13 + x^11 + 1)
    reg [15:0] lfsr;

    // 4. Trạng thái LFU (bộ đếm tần suất 4-bit cho mỗi Way: 128 x 2 x 4 = 1024 bit)
    reg [3:0] freq0 [0:NUM_SETS-1];
    reg [3:0] freq1 [0:NUM_SETS-1];

    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr <= 16'hACE1;
            for (i = 0; i < NUM_SETS; i = i + 1) begin
                lru_mem[i]  <= 1'b0;
                fifo_ptr[i] <= 1'b0;
                freq0[i]    <= 4'd0;
                freq1[i]    <= 4'd0;
            end
        end else begin
            // LFSR dịch liên tục mỗi chu kỳ xung nhịp
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};

            // Cập nhật True LRU cả khi Hit lẫn khi Refill
            if (hit_update || refill_update) begin
                lru_mem[index] <= ~access_way;
            end

            // Cập nhật FIFO chỉ khi nạp dòng mới (Refill)
            if (refill_update) begin
                fifo_ptr[index] <= ~access_way;
            end

            // Cập nhật LFU: tăng bão hòa khi Hit, khởi tạo = 1 khi Refill
            if (hit_update) begin
                if (access_way == 1'b0) begin
                    if (freq0[index] < 4'd15) freq0[index] <= freq0[index] + 4'd1;
                end else begin
                    if (freq1[index] < 4'd15) freq1[index] <= freq1[index] + 4'd1;
                end
            end else if (refill_update) begin
                if (access_way == 1'b0) begin
                    freq0[index] <= 4'd1;
                end else begin
                    freq1[index] <= 4'd1;
                end
            end
        end
    end

    assign lru_bit = lru_mem[index];

    // Chọn Victim Way tổ hợp: ưu tiên Way trống trước, đầy cả 2 Way mới áp dụng thuật toán
    always @(*) begin
        if (valid0 == 1'b0) begin
            victim_way = 1'b0;
        end else if (valid1 == 1'b0) begin
            victim_way = 1'b1;
        end else begin
            case (POLICY)
                0: victim_way = lru_mem[index];   // True LRU
                1: victim_way = fifo_ptr[index];  // FIFO
                2: victim_way = lfsr[0];          // Random (LFSR)
                3: begin                          // LFU + LRU tie-break
                    if (freq0[index] < freq1[index]) begin
                        victim_way = 1'b0;
                    end else if (freq1[index] < freq0[index]) begin
                        victim_way = 1'b1;
                    end else begin
                        victim_way = lru_mem[index];
                    end
                end
                default: victim_way = lru_mem[index];
            endcase
        end
    end

endmodule
