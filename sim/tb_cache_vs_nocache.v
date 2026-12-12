// tb_cache_vs_nocache.v - Benchmark so sánh thời gian xử lý: Có Cache vs. Không có Cache
// Chạy song song cache_top (4KB 2-Way LRU) và nocache_controller (truy cập DRAM trực tiếp)

`timescale 1ns / 1ps
`include "../rtl/cache_defines.vh"

module tb_cache_vs_nocache;

    parameter DRAM_LAT = 6;

    reg clk;
    reg rst_n;

    // Giao diện Cache DUT
    reg                      c_cpu_req;
    reg                      c_cpu_we;
    reg  [`ADDR_WIDTH-1:0]   c_cpu_addr;
    reg  [`DATA_WIDTH-1:0]   c_cpu_wdata;
    wire [`DATA_WIDTH-1:0]   c_cpu_rdata;
    wire                     c_cpu_ready;
    wire                     c_mem_req, c_mem_we;
    wire [`ADDR_WIDTH-1:0]   c_mem_addr;
    wire [`LINE_WIDTH-1:0]   c_mem_wdata, c_mem_rdata;
    wire                     c_mem_ready;
    wire                     c_hit_out, c_miss_out;
    wire [2:0]               c_state_out;

    // Giao diện No-Cache DUT
    reg                      nc_cpu_req;
    reg                      nc_cpu_we;
    reg  [`ADDR_WIDTH-1:0]   nc_cpu_addr;
    reg  [`DATA_WIDTH-1:0]   nc_cpu_wdata;
    wire [`DATA_WIDTH-1:0]   nc_cpu_rdata;
    wire                     nc_cpu_ready;
    wire                     nc_mem_req, nc_mem_we;
    wire [`ADDR_WIDTH-1:0]   nc_mem_addr;
    wire [`DATA_WIDTH-1:0]   nc_mem_wdata, nc_mem_rdata;
    wire                     nc_mem_ready;

    // Bộ nhớ tham chiếu kiểm tra toàn vẹn dữ liệu (256 KB = 65536 words)
    reg [`DATA_WIDTH-1:0]    golden_mem [0:65535];

    // Bộ đếm hiệu năng
    integer c_accesses, c_reads, c_writes, c_hits, c_misses, c_wbs, c_dram_tx;
    integer c_total_cycles, nc_total_cycles, nc_dram_tx;
    integer test_errors;
    reg     counting_en;

    integer csv_fd;
    reg [1023:0] csv_path;

    // Clock 100 MHz (chu kỳ 10 ns)
    always #5 clk = ~clk;

    cache_top u_cache_dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .cpu_req   (c_cpu_req),
        .cpu_we    (c_cpu_we),
        .cpu_addr  (c_cpu_addr),
        .cpu_wdata (c_cpu_wdata),
        .cpu_rdata (c_cpu_rdata),
        .cpu_ready (c_cpu_ready),
        .mem_req   (c_mem_req),
        .mem_we    (c_mem_we),
        .mem_addr  (c_mem_addr),
        .mem_wdata (c_mem_wdata),
        .mem_rdata (c_mem_rdata),
        .mem_ready (c_mem_ready),
        .hit_out   (c_hit_out),
        .miss_out  (c_miss_out),
        .state_out (c_state_out)
    );

    main_memory_model #(
        .LATENCY_CYCLES(DRAM_LAT)
    ) u_main_memory (
        .clk       (clk),
        .rst_n     (rst_n),
        .mem_req   (c_mem_req),
        .mem_we    (c_mem_we),
        .mem_addr  (c_mem_addr),
        .mem_wdata (c_mem_wdata),
        .mem_rdata (c_mem_rdata),
        .mem_ready (c_mem_ready)
    );

    nocache_controller u_nocache_dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .cpu_req   (nc_cpu_req),
        .cpu_we    (nc_cpu_we),
        .cpu_addr  (nc_cpu_addr),
        .cpu_wdata (nc_cpu_wdata),
        .cpu_rdata (nc_cpu_rdata),
        .cpu_ready (nc_cpu_ready),
        .mem_req   (nc_mem_req),
        .mem_we    (nc_mem_we),
        .mem_addr  (nc_mem_addr),
        .mem_wdata (nc_mem_wdata),
        .mem_rdata (nc_mem_rdata),
        .mem_ready (nc_mem_ready)
    );

    direct_dram_model #(
        .LATENCY_CYCLES(DRAM_LAT)
    ) u_direct_dram (
        .clk       (clk),
        .rst_n     (rst_n),
        .mem_req   (nc_mem_req),
        .mem_we    (nc_mem_we),
        .mem_addr  (nc_mem_addr),
        .mem_wdata (nc_mem_wdata),
        .mem_rdata (nc_mem_rdata),
        .mem_ready (nc_mem_ready)
    );

    // Đếm sự kiện Hit/Miss/WB/DRAM transaction
    always @(posedge clk) begin
        if (rst_n && counting_en) begin
            if (c_hit_out)  c_hits   <= c_hits + 1;
            if (c_miss_out) c_misses <= c_misses + 1;
            if (c_state_out == `STATE_WRITE_BACK && c_mem_ready) c_wbs <= c_wbs + 1;
            if (c_mem_ready)  c_dram_tx  <= c_dram_tx + 1;
            if (nc_mem_ready) nc_dram_tx <= nc_dram_tx + 1;
        end
    end

    // Khởi tạo lại bộ nhớ và reset toàn hệ thống trước mỗi workload
    task reset_all;
        integer idx;
        reg [31:0] w0, w1, w2, w3;
        begin
            counting_en     = 0;
            c_cpu_req       = 0;
            c_cpu_we        = 0;
            c_cpu_addr      = 0;
            c_cpu_wdata     = 0;
            nc_cpu_req      = 0;
            nc_cpu_we       = 0;
            nc_cpu_addr     = 0;
            nc_cpu_wdata    = 0;
            rst_n           = 0;

            for (idx = 0; idx < 16384; idx = idx + 1) begin
                w0 = 32'h1000_0000 | (idx * 16 + 0);
                w1 = 32'h1000_0000 | (idx * 16 + 4);
                w2 = 32'h1000_0000 | (idx * 16 + 8);
                w3 = 32'h1000_0000 | (idx * 16 + 12);
                u_main_memory.mem_storage[idx] = {w3, w2, w1, w0};
            end
            for (idx = 0; idx < 65536; idx = idx + 1) begin
                u_direct_dram.mem_storage[idx] = 32'h1000_0000 | (idx * 4);
                golden_mem[idx]                = 32'h1000_0000 | (idx * 4);
            end

            c_accesses      = 0;
            c_reads         = 0;
            c_writes        = 0;
            c_hits          = 0;
            c_misses        = 0;
            c_wbs           = 0;
            c_dram_tx       = 0;
            c_total_cycles  = 0;
            nc_total_cycles = 0;
            nc_dram_tx      = 0;

            repeat (3) @(posedge clk);
            rst_n = 1;
            repeat (2) @(posedge clk);
            counting_en = 1;
        end
    endtask

    // Thực thi đồng thời 1 giao dịch trên cả Cache và No-Cache để đo chính xác số chu kỳ
    task run_access(
        input        we,
        input [31:0] addr,
        input [31:0] wdata
    );
        reg        c_done, nc_done;
        integer    c_lat, nc_lat;
        reg [31:0] c_rval, nc_rval;
        begin
            @(posedge clk);
            c_cpu_req    <= 1'b1;
            c_cpu_we     <= we;
            c_cpu_addr   <= addr;
            c_cpu_wdata  <= wdata;

            nc_cpu_req   <= 1'b1;
            nc_cpu_we    <= we;
            nc_cpu_addr  <= addr;
            nc_cpu_wdata <= wdata;

            c_accesses = c_accesses + 1;
            if (we) c_writes = c_writes + 1;
            else    c_reads  = c_reads + 1;

            c_done  = 1'b0;
            nc_done = 1'b0;
            c_lat   = 0;
            nc_lat  = 0;

            @(posedge clk);
            #1;
            while (!c_done || !nc_done) begin
                if (!c_done) begin
                    c_lat = c_lat + 1;
                    if (c_cpu_ready) begin
                        c_done  = 1'b1;
                        c_rval  = c_cpu_rdata;
                        c_cpu_req <= 1'b0;
                    end
                end
                if (!nc_done) begin
                    nc_lat = nc_lat + 1;
                    if (nc_cpu_ready) begin
                        nc_done = 1'b1;
                        nc_rval = nc_cpu_rdata;
                        nc_cpu_req <= 1'b0;
                    end
                end
                if (!c_done || !nc_done) begin
                    @(posedge clk);
                    #1;
                end
            end

            c_total_cycles  = c_total_cycles + c_lat;
            nc_total_cycles = nc_total_cycles + nc_lat;

            if (!we) begin
                if (c_rval !== golden_mem[addr[17:2]]) begin
                    $display("  [ERROR] Cache READ @ 0x%08h: exp=0x%08h, got=0x%08h",
                             addr, golden_mem[addr[17:2]], c_rval);
                    test_errors = test_errors + 1;
                end
                if (nc_rval !== golden_mem[addr[17:2]]) begin
                    $display("  [ERROR] NoCache READ @ 0x%08h: exp=0x%08h, got=0x%08h",
                             addr, golden_mem[addr[17:2]], nc_rval);
                    test_errors = test_errors + 1;
                end
            end else begin
                golden_mem[addr[17:2]] = wdata;
            end

            @(posedge clk);
        end
    endtask

    // Ghi 1 dòng kết quả workload ra console và CSV
    task report_workload(input [255:0] name);
        real hit_rate, c_amat, nc_amat, c_time_us, nc_time_us, speedup, dram_red_pct;
        begin
            #20;
            counting_en  = 0;
            hit_rate     = (c_hits * 100.0) / c_accesses;
            c_amat       = (c_total_cycles * 1.0) / c_accesses;
            nc_amat      = (nc_total_cycles * 1.0) / c_accesses;
            c_time_us    = c_total_cycles * 0.01;  // 10 ns/chu kỳ = 0.01 us
            nc_time_us   = nc_total_cycles * 0.01;
            speedup      = (nc_total_cycles * 1.0) / c_total_cycles;
            dram_red_pct = ((nc_dram_tx - c_dram_tx) * 100.0) / nc_dram_tx;

            $display("  %-22s | N=%4d | HR=%6.2f%% | Cache=%6d ck (%6.2f us) | NoCache=%6d ck (%6.2f us) | Speedup=%4.2fx | WB=%3d | DRAM_Tx=%4d vs %4d",
                     name, c_accesses, hit_rate, c_total_cycles, c_time_us,
                     nc_total_cycles, nc_time_us, speedup, c_wbs, c_dram_tx, nc_dram_tx);

            $fwrite(csv_fd, "%0s,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0.2f,%0d,%0.2f,%0.2f,%0.2f,%0d,%0.2f,%0.2f,%0.2f,%0.3f,%0d,%0d,%0.2f\n",
                    name, DRAM_LAT, c_accesses, c_reads, c_writes, c_hits, c_misses, c_wbs,
                    hit_rate, c_total_cycles, c_time_us, c_amat, c_amat * 10.0,
                    nc_total_cycles, nc_time_us, nc_amat, nc_amat * 10.0, speedup,
                    c_dram_tx, nc_dram_tx, dram_red_pct);
        end
    endtask

    integer p, i, s, b;
    reg [31:0] lfsr32;
    reg [31:0] addr_tmp;
    reg        we_tmp;

    initial begin
        clk         = 0;
        rst_n       = 0;
        test_errors = 0;
        counting_en = 0;

        if (!$value$plusargs("OUTCSV=%s", csv_path)) begin
            csv_path = "sim/results_cache_vs_nocache.csv";
        end
        csv_fd = $fopen(csv_path, "w");
        $fwrite(csv_fd, "workload,dram_lat,accesses,reads,writes,hits,misses,writebacks,hit_rate_pct,cache_cycles,cache_time_us,cache_amat_cycles,cache_amat_ns,nocache_cycles,nocache_time_us,nocache_amat_cycles,nocache_amat_ns,speedup,cache_dram_tx,nocache_dram_tx,dram_tx_reduction_pct\n");

        $display("================================================================================");
        $display("   BENCHMARK: WITH-CACHE (4KB 2-WAY LRU) vs. NO-CACHE (DIRECT DRAM) [LAT=%0d]", DRAM_LAT);
        $display("================================================================================");

        // W1: Sequential Streaming 8KB (2048 reads, stride 4B)
        reset_all();
        for (i = 0; i < 2048; i = i + 1) begin
            run_access(1'b0, i * 4, 32'h0);
        end
        report_workload("W1_Sequential_8KB");

        // W2: Hot Loop 2KB (4 passes x 512 words = 2048 accesses, 75% R / 25% W)
        reset_all();
        for (p = 0; p < 4; p = p + 1) begin
            for (i = 0; i < 512; i = i + 1) begin
                we_tmp = ((i & 3) == 3);
                run_access(we_tmp, i * 4, 32'hA000_0000 + p * 1024 + i);
            end
        end
        report_workload("W2_HotLoop_2KB");

        // W3: Strided 64B across 8KB (8 passes x 128 accesses = 1024 accesses, 80% R / 20% W)
        reset_all();
        for (p = 0; p < 8; p = p + 1) begin
            for (i = 0; i < 128; i = i + 1) begin
                we_tmp = ((i % 5) == 4);
                run_access(we_tmp, i * 64, 32'hB000_0000 + p * 256 + i);
            end
        end
        report_workload("W3_Strided_64B_8KB");

        // W4: Write-Heavy Read-Modify-Write 2KB (4 passes x 128 lines x 2 ops = 1024 accesses, 50% R / 50% W)
        reset_all();
        for (p = 0; p < 4; p = p + 1) begin
            for (i = 0; i < 128; i = i + 1) begin
                addr_tmp = i * 16;
                run_access(1'b0, addr_tmp, 32'h0);
                run_access(1'b1, addr_tmp, 32'hC000_0000 + p * 512 + i);
            end
        end
        report_workload("W4_WriteHeavy_2KB");

        // W5: 2-Way Set Conflict Stride 2KB (16 sets x 32 rounds x 2 blocks = 1024 accesses, 75% R / 25% W)
        reset_all();
        for (s = 0; s < 16; s = s + 1) begin
            for (p = 0; p < 32; p = p + 1) begin
                we_tmp = ((p & 3) == 3);
                run_access(we_tmp, s * 16, 32'hD000_0000 + s * 64 + p);
                run_access(we_tmp, 32'h0800 + s * 16, 32'hE000_0000 + s * 64 + p);
            end
        end
        report_workload("W5_Conflict2Way_2KB");

        // W6: Uniform Random 32KB (1024 accesses, 70% R / 30% W)
        reset_all();
        lfsr32 = 32'hDEAD_BEEF;
        for (i = 0; i < 1024; i = i + 1) begin
            lfsr32 = {lfsr32[30:0], lfsr32[31] ^ lfsr32[21] ^ lfsr32[1] ^ lfsr32[0]};
            addr_tmp = {17'd0, lfsr32[12:0], 2'b00}; // 8192 words = 32 KB
            we_tmp   = ((i % 10) >= 7);
            run_access(we_tmp, addr_tmp, 32'hF000_0000 + i);
        end
        report_workload("W6_Random_32KB");

        $fclose(csv_fd);
        $display("================================================================================");
        $display("  CSV saved to: %0s | Verification Errors: %0d", csv_path, test_errors);
        $display("================================================================================");
        if (test_errors != 0) $fatal(1, "Verification errors detected!");
        $finish;
    end

endmodule
