@echo off
REM Script chay hoi quy RTL, benchmark Cache vs No-Cache, so sanh thuat toan thay the va ve bieu do

pushd "%~dp0.."

set IVERILOG=iverilog
set VVP=vvp

where iverilog >nul 2>nul
if %ERRORLEVEL% NEQ 0 (
    if exist "C:\iverilog\bin\iverilog.exe" (
        set IVERILOG="C:\iverilog\bin\iverilog.exe"
        set VVP="C:\iverilog\bin\vvp.exe"
    ) else (
        echo [ERROR] Cannot find Icarus Verilog on this system.
        popd
        exit /b 1
    )
)

echo [1/6] Running Functional Regression (tb_cache_top)...
%IVERILOG% -I rtl -o sim/cache_sim.out rtl/cache_top.v rtl/cache_controller.v rtl/tag_array.v rtl/data_array.v rtl/lru_logic.v sim/main_memory_model.v sim/tb_cache_top.v
if %ERRORLEVEL% NEQ 0 exit /b 1
%VVP% sim/cache_sim.out
if %ERRORLEVEL% NEQ 0 exit /b 1

echo [2/6] Running Cache vs. No-Cache Benchmark (LATENCY_CYCLES = 6)...
%IVERILOG% -I rtl -o sim/bench_nc_L6.out rtl/cache_top.v rtl/cache_controller.v rtl/tag_array.v rtl/data_array.v rtl/lru_logic.v rtl/nocache_controller.v sim/main_memory_model.v sim/direct_dram_model.v sim/tb_cache_vs_nocache.v
if %ERRORLEVEL% NEQ 0 exit /b 1
%VVP% sim/bench_nc_L6.out +OUTCSV=sim/results_cache_vs_nocache.csv
if %ERRORLEVEL% NEQ 0 exit /b 1

echo [3/6] Running DRAM Latency Sweep (L = 4, 6, 10, 15)...
%IVERILOG% -I rtl -Ptb_cache_vs_nocache.DRAM_LAT=4  -o sim/bench_nc_L4.out  rtl/cache_top.v rtl/cache_controller.v rtl/tag_array.v rtl/data_array.v rtl/lru_logic.v rtl/nocache_controller.v sim/main_memory_model.v sim/direct_dram_model.v sim/tb_cache_vs_nocache.v
if %ERRORLEVEL% NEQ 0 exit /b 1
%VVP% sim/bench_nc_L4.out  +OUTCSV=sim/results_sweep_L4.csv
if %ERRORLEVEL% NEQ 0 exit /b 1

%VVP% sim/bench_nc_L6.out  +OUTCSV=sim/results_sweep_L6.csv
if %ERRORLEVEL% NEQ 0 exit /b 1

%IVERILOG% -I rtl -Ptb_cache_vs_nocache.DRAM_LAT=10 -o sim/bench_nc_L10.out rtl/cache_top.v rtl/cache_controller.v rtl/tag_array.v rtl/data_array.v rtl/lru_logic.v rtl/nocache_controller.v sim/main_memory_model.v sim/direct_dram_model.v sim/tb_cache_vs_nocache.v
if %ERRORLEVEL% NEQ 0 exit /b 1
%VVP% sim/bench_nc_L10.out +OUTCSV=sim/results_sweep_L10.csv
if %ERRORLEVEL% NEQ 0 exit /b 1

%IVERILOG% -I rtl -Ptb_cache_vs_nocache.DRAM_LAT=15 -o sim/bench_nc_L15.out rtl/cache_top.v rtl/cache_controller.v rtl/tag_array.v rtl/data_array.v rtl/lru_logic.v rtl/nocache_controller.v sim/main_memory_model.v sim/direct_dram_model.v sim/tb_cache_vs_nocache.v
if %ERRORLEVEL% NEQ 0 exit /b 1
%VVP% sim/bench_nc_L15.out +OUTCSV=sim/results_sweep_L15.csv
if %ERRORLEVEL% NEQ 0 exit /b 1

echo [4/6] Running Replacement Policy Comparison (True LRU vs FIFO vs Random vs LFU)...
%IVERILOG% -I rtl -o sim/bench_repl.out rtl/cache_top_policy.v rtl/cache_controller.v rtl/tag_array.v rtl/data_array.v rtl/replacement_policy.v sim/main_memory_model.v sim/tb_replacement_compare.v
if %ERRORLEVEL% NEQ 0 exit /b 1
%VVP% sim/bench_repl.out
if %ERRORLEVEL% NEQ 0 exit /b 1

echo [5/6] Generating Publication-Quality Vector Charts (PDF)...
python scripts/plot_benchmarks.py
if %ERRORLEVEL% NEQ 0 exit /b 1

echo [6/6] All benchmarks and charts completed successfully!
popd
