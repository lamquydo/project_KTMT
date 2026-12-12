// tb_replacement_compare.v - So sánh thời gian xử lý và Hit Rate của 4 thuật toán thay thế
// (True LRU vs. FIFO vs. Random LFSR vs. LFU) trên cùng cấu hình Cache 4KB 2-Way Set-Associative

`timescale 1ns / 1ps
`include "../rtl/cache_defines.vh"

module tb_replacement_compare;

    parameter DRAM_LAT = 6;
    localparam NUM_POL = 4; // 0: True_LRU, 1: FIFO, 2: Random, 3: LFU

    reg clk;
    reg rst_n;

    reg                      cpu_req   [0:NUM_POL-1];
    reg                      cpu_we    [0:NUM_POL-1];
    reg  [`ADDR_WIDTH-1:0]   cpu_addr  [0:NUM_POL-1];
    reg  [`DATA_WIDTH-1:0]   cpu_wdata [0:NUM_POL-1];
    wire [`DATA_WIDTH-1:0]   cpu_rdata [0:NUM_POL-1];
    wire                     cpu_ready [0:NUM_POL-1];

    wire                     mem_req   [0:NUM_POL-1];
    wire                     mem_we    [0:NUM_POL-1];
    wire [`ADDR_WIDTH-1:0]   mem_addr  [0:NUM_POL-1];
    wire [`LINE_WIDTH-1:0]   mem_wdata [0:NUM_POL-1];
    wire [`LINE_WIDTH-1:0]   mem_rdata [0:NUM_POL-1];
    wire                     mem_ready [0:NUM_POL-1];

    wire                     hit_out   [0:NUM_POL-1];
    wire                     miss_out  [0:NUM_POL-1];
    wire [2:0]               state_out [0:NUM_POL-1];

    reg [`DATA_WIDTH-1:0] golden_mem [0:65535];

    integer accesses;
    integer reads;
    integer writes;
    integer hits         [0:NUM_POL-1];
    integer misses       [0:NUM_POL-1];
    integer writebacks   [0:NUM_POL-1];
    integer dram_tx      [0:NUM_POL-1];
    integer total_cycles [0:NUM_POL-1];
    integer test_errors;
    reg     counting_en;

    integer csv_fd;

    always #5 clk = ~clk;

    genvar g;
    generate
        for (g = 0; g < NUM_POL; g = g + 1) begin : gen_pol
            cache_top_policy #(
                .REPL_POLICY(g)
            ) u_dut (
                .clk       (clk),
                .rst_n     (rst_n),
                .cpu_req   (cpu_req[g]),
                .cpu_we    (cpu_we[g]),
                .cpu_addr  (cpu_addr[g]),
                .cpu_wdata (cpu_wdata[g]),
                .cpu_rdata (cpu_rdata[g]),
                .cpu_ready (cpu_ready[g]),
                .mem_req   (mem_req[g]),
                .mem_we    (mem_we[g]),
                .mem_addr  (mem_addr[g]),
                .mem_wdata (mem_wdata[g]),
                .mem_rdata (mem_rdata[g]),
                .mem_ready (mem_ready[g]),
                .hit_out   (hit_out[g]),
                .miss_out  (miss_out[g]),
                .state_out (state_out[g])
            );

            main_memory_model #(
                .LATENCY_CYCLES(DRAM_LAT)
            ) u_mem (
                .clk       (clk),
                .rst_n     (rst_n),
                .mem_req   (mem_req[g]),
                .mem_we    (mem_we[g]),
                .mem_addr  (mem_addr[g]),
                .mem_wdata (mem_wdata[g]),
                .mem_rdata (mem_rdata[g]),
                .mem_ready (mem_ready[g])
            );
        end
    endgenerate

    integer k;
    always @(posedge clk) begin
        if (rst_n && counting_en) begin
            for (k = 0; k < NUM_POL; k = k + 1) begin
                if (hit_out[k])  hits[k]   <= hits[k] + 1;
                if (miss_out[k]) misses[k] <= misses[k] + 1;
                if (state_out[k] == `STATE_WRITE_BACK && mem_ready[k]) writebacks[k] <= writebacks[k] + 1;
                if (mem_ready[k]) dram_tx[k] <= dram_tx[k] + 1;
            end
        end
    end

    task reset_all;
        integer idx, p_idx;
        reg [31:0] w0, w1, w2, w3;
        begin
            counting_en = 0;
            rst_n       = 0;
            accesses    = 0;
            reads       = 0;
            writes      = 0;

            for (p_idx = 0; p_idx < NUM_POL; p_idx = p_idx + 1) begin
                cpu_req[p_idx]      = 0;
                cpu_we[p_idx]       = 0;
                cpu_addr[p_idx]     = 0;
                cpu_wdata[p_idx]    = 0;
                hits[p_idx]         = 0;
                misses[p_idx]       = 0;
                writebacks[p_idx]   = 0;
                dram_tx[p_idx]      = 0;
                total_cycles[p_idx] = 0;
            end

            for (idx = 0; idx < 16384; idx = idx + 1) begin
                w0 = 32'h1000_0000 | (idx * 16 + 0);
                w1 = 32'h1000_0000 | (idx * 16 + 4);
                w2 = 32'h1000_0000 | (idx * 16 + 8);
                w3 = 32'h1000_0000 | (idx * 16 + 12);
                gen_pol[0].u_mem.mem_storage[idx] = {w3, w2, w1, w0};
                gen_pol[1].u_mem.mem_storage[idx] = {w3, w2, w1, w0};
                gen_pol[2].u_mem.mem_storage[idx] = {w3, w2, w1, w0};
                gen_pol[3].u_mem.mem_storage[idx] = {w3, w2, w1, w0};
            end
            for (idx = 0; idx < 65536; idx = idx + 1) begin
                golden_mem[idx] = 32'h1000_0000 | (idx * 4);
            end

            repeat (3) @(posedge clk);
            rst_n = 1;
            repeat (2) @(posedge clk);
            counting_en = 1;
        end
    endtask

    task run_access(
        input        we,
        input [31:0] addr,
        input [31:0] wdata
    );
        reg [NUM_POL-1:0] done;
        integer           lat   [0:NUM_POL-1];
        reg [31:0]        rval  [0:NUM_POL-1];
        integer           p_idx;
        begin
            @(posedge clk);
            for (p_idx = 0; p_idx < NUM_POL; p_idx = p_idx + 1) begin
                cpu_req[p_idx]   <= 1'b1;
                cpu_we[p_idx]    <= we;
                cpu_addr[p_idx]  <= addr;
                cpu_wdata[p_idx] <= wdata;
                done[p_idx]       = 1'b0;
                lat[p_idx]        = 0;
            end

            accesses = accesses + 1;
            if (we) writes = writes + 1;
            else    reads  = reads + 1;

            @(posedge clk);
            #1;
            while (done != {NUM_POL{1'b1}}) begin
                for (p_idx = 0; p_idx < NUM_POL; p_idx = p_idx + 1) begin
                    if (!done[p_idx]) begin
                        lat[p_idx] = lat[p_idx] + 1;
                        if (cpu_ready[p_idx]) begin
                            done[p_idx]     = 1'b1;
                            rval[p_idx]     = cpu_rdata[p_idx];
                            cpu_req[p_idx] <= 1'b0;
                        end
                    end
                end
                if (done != {NUM_POL{1'b1}}) begin
                    @(posedge clk);
                    #1;
                end
            end

            for (p_idx = 0; p_idx < NUM_POL; p_idx = p_idx + 1) begin
                total_cycles[p_idx] = total_cycles[p_idx] + lat[p_idx];
                if (!we && (rval[p_idx] !== golden_mem[addr[17:2]])) begin
                    $display("  [ERROR] Policy %0d READ @ 0x%08h: exp=0x%08h, got=0x%08h",
                             p_idx, addr, golden_mem[addr[17:2]], rval[p_idx]);
                    test_errors = test_errors + 1;
                end
            end
            if (we) begin
                golden_mem[addr[17:2]] = wdata;
            end

            @(posedge clk);
        end
    endtask

    task report_workload(input [255:0] wname);
        integer p_idx;
        reg [127:0] pname;
        real hit_rate, amat_c, time_us, speedup;
        begin
            #20;
            counting_en = 0;
            $display("\n  --- %0s (Accesses: %0d, R: %0d, W: %0d) ---", wname, accesses, reads, writes);
            for (p_idx = 0; p_idx < NUM_POL; p_idx = p_idx + 1) begin
                case (p_idx)
                    0: pname = "True_LRU";
                    1: pname = "FIFO";
                    2: pname = "Random_LFSR";
                    3: pname = "LFU_4bit";
                endcase
                hit_rate = (hits[p_idx] * 100.0) / accesses;
                amat_c   = (total_cycles[p_idx] * 1.0) / accesses;
                time_us  = total_cycles[p_idx] * 0.01;
                speedup  = (accesses * 8.0) / total_cycles[p_idx]; // NoCache = 8 cycles/access @ LAT=6

                $display("    %-12s | Hits=%4d Miss=%4d WB=%3d | HR=%6.2f%% | Cycles=%6d (%6.2f us) | AMAT=%5.2f ck | Speedup=%4.2fx",
                         pname, hits[p_idx], misses[p_idx], writebacks[p_idx], hit_rate,
                         total_cycles[p_idx], time_us, amat_c, speedup);

                $fwrite(csv_fd, "%0s,%0s,%0d,%0d,%0d,%0d,%0d,%0d,%0.2f,%0d,%0.2f,%0.2f,%0.2f,%0.3f,%0d\n",
                        wname, pname, accesses, reads, writes, hits[p_idx], misses[p_idx],
                        writebacks[p_idx], hit_rate, total_cycles[p_idx], time_us,
                        amat_c, amat_c * 10.0, speedup, dram_tx[p_idx]);
            end
        end
    endtask

    integer s, r, i, rnd;
    reg [31:0] lfsr32;
    reg [31:0] addr_tmp;
    reg        we_tmp;

    initial begin
        clk         = 0;
        rst_n       = 0;
        test_errors = 0;
        counting_en = 0;

        csv_fd = $fopen("sim/results_replacement_compare.csv", "w");
        $fwrite(csv_fd, "workload,policy,accesses,reads,writes,hits,misses,writebacks,hit_rate_pct,total_cycles,time_us_100mhz,amat_cycles,amat_ns,speedup_vs_nocache,dram_tx\n");

        $display("================================================================================");
        $display("   BENCHMARK: REPLACEMENT POLICY COMPARISON (True LRU vs FIFO vs Random vs LFU)");
        $display("================================================================================");

        // R1: Recency Skew (Hot-Cold): A, B, A, C, A, D, A, E (16 sets x 8 rounds x 8 = 1024)
        reset_all();
        for (s = 0; s < 16; s = s + 1) begin
            for (r = 0; r < 8; r = r + 1) begin
                run_access(1'b0, 32'h0000 + s * 16, 32'h0);
                run_access(1'b1, 32'h0800 + s * 16, 32'h1100_0000 + r);
                run_access(1'b0, 32'h0000 + s * 16, 32'h0);
                run_access(1'b0, 32'h1000 + s * 16, 32'h0);
                run_access(1'b0, 32'h0000 + s * 16, 32'h0);
                run_access(1'b1, 32'h1800 + s * 16, 32'h2200_0000 + r);
                run_access(1'b0, 32'h0000 + s * 16, 32'h0);
                run_access(1'b0, 32'h2000 + s * 16, 32'h0);
            end
        end
        report_workload("R1_Recency_HotCold");

        // R2: Frequency Skew + Burst Scan: A x4, B, C, A x4, D, E, A x4 (16 sets x 4 rounds x 16 = 1024)
        reset_all();
        for (s = 0; s < 16; s = s + 1) begin
            for (r = 0; r < 4; r = r + 1) begin
                repeat (4) run_access(1'b0, 32'h0000 + s * 16, 32'h0);
                run_access(1'b1, 32'h0800 + s * 16, 32'h3300_0000 + r);
                run_access(1'b0, 32'h1000 + s * 16, 32'h0);
                repeat (4) run_access(1'b0, 32'h0000 + s * 16, 32'h0);
                run_access(1'b1, 32'h1800 + s * 16, 32'h4400_0000 + r);
                run_access(1'b0, 32'h2000 + s * 16, 32'h0);
                repeat (4) run_access(1'b0, 32'h0000 + s * 16, 32'h0);
            end
        end
        report_workload("R2_Freq_BurstScan");

        // R3: Cyclic 3-Block Thrashing: A -> B -> C (16 sets x 21 rounds x 3 = 1008)
        reset_all();
        for (s = 0; s < 16; s = s + 1) begin
            for (r = 0; r < 21; r = r + 1) begin
                we_tmp = ((r % 5) == 4);
                run_access(we_tmp, 32'h0000 + s * 16, 32'h5500_0000 + r);
                run_access(1'b0,   32'h0800 + s * 16, 32'h0);
                run_access(1'b0,   32'h1000 + s * 16, 32'h0);
            end
        end
        report_workload("R3_Cyclic_Thrash");

        // R4: Phase Change Shift: Phase 1 (A x12, B x4) -> Phase 2 (B, C x24) (16 sets x 64 = 1024)
        reset_all();
        for (s = 0; s < 16; s = s + 1) begin
            for (r = 0; r < 12; r = r + 1) begin
                run_access(1'b0, 32'h0000 + s * 16, 32'h0);
            end
            for (r = 0; r < 4; r = r + 1) begin
                run_access(1'b1, 32'h0800 + s * 16, 32'h6600_0000 + r);
            end
            for (r = 0; r < 24; r = r + 1) begin
                we_tmp = ((r % 6) == 5);
                run_access(we_tmp, 32'h0800 + s * 16, 32'h7700_0000 + r);
                run_access(1'b0,   32'h1000 + s * 16, 32'h0);
            end
        end
        report_workload("R4_Phase_Shift");

        // R5: Mixed Zipf-like Workload (2048 accesses: 70% hot 2KB, 20% warm 4-8KB, 10% cold 16-32KB)
        reset_all();
        lfsr32 = 32'hCAFE_1234;
        for (i = 0; i < 1024; i = i + 1) begin
            lfsr32 = {lfsr32[30:0], lfsr32[31] ^ lfsr32[21] ^ lfsr32[1] ^ lfsr32[0]};
            rnd = lfsr32[7:0] % 10;
            we_tmp = ((i & 3) == 3);
            if (rnd < 7) begin
                // Hot 2KB (128 lines, 2-word spatial burst)
                addr_tmp = {21'd0, lfsr32[14:8], 4'b0000};
                run_access(we_tmp, addr_tmp, 32'h8800_0000 + i);
                run_access(1'b0,   addr_tmp + 4, 32'h0);
            end else if (rnd < 9) begin
                // Warm conflicting 4KB..8KB
                addr_tmp = 32'h1000 + {20'd0, lfsr32[15:8], 4'b0000};
                run_access(we_tmp, addr_tmp, 32'h9900_0000 + i);
                run_access(1'b0,   addr_tmp + 4, 32'h0);
            end else begin
                // Cold 16KB..32KB
                addr_tmp = 32'h4000 + {18'd0, lfsr32[17:8], 4'b0000};
                run_access(1'b0, addr_tmp, 32'h0);
                run_access(1'b0, addr_tmp + 4, 32'h0);
            end
        end
        report_workload("R5_Mixed_Zipf");

        $fclose(csv_fd);
        $display("\n================================================================================");
        $display("  CSV saved to: sim/results_replacement_compare.csv | Verification Errors: %0d", test_errors);
        $display("================================================================================");
        if (test_errors != 0) $fatal(1, "Verification errors detected!");
        $finish;
    end

endmodule
