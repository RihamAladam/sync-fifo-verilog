`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// tb_sync_fifo.v
// Self-checking testbench for sync_fifo.
//   - Reference model: a simple circular buffer (array + head/tail/count)
//   - Checker: compares rdata, full, empty and count every cycle (on negedge)
//   - Directed tests: reset, fill, overflow, drain, underflow, mid-run reset
//   - Random traffic: simultaneous reads and writes
//   - Coverage counters: every key scenario must be hit at least once
// Stimulus changes on negedge, the DUT updates on posedge, checks on negedge.
// Prints TEST PASSED / TEST FAILED at the end.
// -----------------------------------------------------------------------------
module tb_sync_fifo;

    parameter WIDTH = 8;
    parameter DEPTH = 8;
    parameter RANDOM_CYCLES = 2000;
    localparam AW = $clog2(DEPTH);

    // ---- DUT signals -----------------------------------------------------------
    reg              clk = 1'b0;
    reg              rst = 1'b1;
    reg              wr_en = 1'b0, rd_en = 1'b0;
    reg  [WIDTH-1:0] wdata = {WIDTH{1'b0}};
    wire [WIDTH-1:0] rdata;
    wire             full, empty;
    wire [AW:0]      count;

    sync_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (
        .clk(clk), .rst(rst),
        .wr_en(wr_en), .wdata(wdata),
        .rd_en(rd_en), .rdata(rdata),
        .full(full), .empty(empty), .count(count)
    );

    always #5 clk = ~clk;                         // 100 MHz

    // ---- Reference model -------------------------------------------------------
    reg [WIDTH-1:0] model_mem [0:DEPTH-1];
    integer m_head = 0, m_tail = 0, m_count = 0;
    reg [WIDTH-1:0] exp_rdata = {WIDTH{1'b0}};
    reg             wr_acc, rd_acc;
    integer         m_writes = 0;                 // total accepted writes

    // ---- Coverage counters -----------------------------------------------------
    integer cov_full = 0, cov_empty_again = 0, cov_overflow = 0;
    integer cov_underflow = 0, cov_simul_rw = 0, cov_wrap = 0;

    always @(posedge clk) begin
        if (rst) begin
            m_head = 0; m_tail = 0; m_count = 0;
            exp_rdata = {WIDTH{1'b0}};
        end else begin
            wr_acc = wr_en && (m_count < DEPTH);
            rd_acc = rd_en && (m_count > 0);

            if (wr_en && m_count == DEPTH) cov_overflow  = cov_overflow + 1;
            if (rd_en && m_count == 0)     cov_underflow = cov_underflow + 1;
            if (wr_acc && rd_acc)          cov_simul_rw  = cov_simul_rw + 1;

            if (rd_acc) begin
                exp_rdata = model_mem[m_head];
                m_head    = (m_head + 1) % DEPTH;
            end
            if (wr_acc) begin
                model_mem[m_tail] = wdata;
                m_tail   = (m_tail + 1) % DEPTH;
                m_writes = m_writes + 1;
                if (m_tail == 0) cov_wrap = cov_wrap + 1;
            end
            m_count = m_count + (wr_acc ? 1 : 0) - (rd_acc ? 1 : 0);

            if (m_count == DEPTH)                 cov_full        = cov_full + 1;
            if (rd_acc && !wr_acc && m_count == 0) cov_empty_again = cov_empty_again + 1;
        end
    end

    // ---- Checker ---------------------------------------------------------------
    integer errors = 0, checks = 0;

    always @(negedge clk) begin
        if (!rst) begin
            checks = checks + 1;
            if (rdata !== exp_rdata) begin
                errors = errors + 1;
                $display("ERROR t=%0t: rdata=%h expected %h", $time, rdata, exp_rdata);
            end
            if (count !== m_count) begin
                errors = errors + 1;
                $display("ERROR t=%0t: count=%0d expected %0d", $time, count, m_count);
            end
            if (full !== (m_count == DEPTH)) begin
                errors = errors + 1;
                $display("ERROR t=%0t: full=%b expected %b", $time, full, (m_count == DEPTH));
            end
            if (empty !== (m_count == 0)) begin
                errors = errors + 1;
                $display("ERROR t=%0t: empty=%b expected %b", $time, empty, (m_count == 0));
            end
            if (full && empty) begin
                errors = errors + 1;
                $display("ERROR t=%0t: full and empty both high", $time);
            end
        end
    end

    // ---- Stimulus helpers (drive on negedge) ------------------------------------
    task idle;
        begin
            @(negedge clk);
            wr_en = 1'b0; rd_en = 1'b0;
        end
    endtask

    task write_word(input [WIDTH-1:0] d);
        begin
            @(negedge clk);
            wr_en = 1'b1; rd_en = 1'b0; wdata = d;
        end
    endtask

    task read_word;
        begin
            @(negedge clk);
            wr_en = 1'b0; rd_en = 1'b1;
        end
    endtask

    integer i, seed;

    // ---- Test sequence ---------------------------------------------------------
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_sync_fifo);
        seed = 2026;

        // 1. Reset
        repeat (2) @(negedge clk);
        rst = 1'b0;
        idle;

        // 2. Fill to full
        for (i = 0; i < DEPTH; i = i + 1) write_word(i + 8'h10);
        idle;

        // 3. Overflow attempts (must be ignored)
        write_word({WIDTH{1'b1}});
        write_word({WIDTH{1'b1}});
        idle;

        // 4. Drain, checking FIFO order
        for (i = 0; i < DEPTH; i = i + 1) read_word;
        idle;

        // 5. Underflow attempts (must be ignored)
        read_word;
        read_word;
        idle;

        // 6. Random traffic: simultaneous reads and writes
        for (i = 0; i < RANDOM_CYCLES; i = i + 1) begin
            @(negedge clk);
            wr_en = ({$random(seed)} % 100) < 55;  // {} makes it unsigned
            rd_en = ({$random(seed)} % 100) < 50;
            wdata = $random(seed);
        end
        idle;

        // 7. Reset while the FIFO holds data
        for (i = 0; i < DEPTH / 2; i = i + 1) write_word(i);
        @(negedge clk);
        wr_en = 1'b0; rd_en = 1'b0; rst = 1'b1;
        @(negedge clk);
        rst = 1'b0;
        idle;
        write_word(8'hA5);
        read_word;
        idle;
        idle;

        // ---- Report ------------------------------------------------------------
        $display("--------------------------------------------------------");
        $display("sync_fifo  WIDTH=%0d  DEPTH=%0d", WIDTH, DEPTH);
        $display("Checks: %0d   Errors: %0d   Accepted writes: %0d", checks, errors, m_writes);
        $display("Coverage:");
        $display("  reached full          : %0d", cov_full);
        $display("  became empty again    : %0d", cov_empty_again);
        $display("  overflow attempts     : %0d", cov_overflow);
        $display("  underflow attempts    : %0d", cov_underflow);
        $display("  simultaneous rd + wr  : %0d", cov_simul_rw);
        $display("  pointer wrap-arounds  : %0d", cov_wrap);
        if (errors == 0 && cov_full > 0 && cov_empty_again > 0 && cov_overflow > 0 &&
            cov_underflow > 0 && cov_simul_rw > 0 && cov_wrap > 0)
            $display("TEST PASSED");
        else
            $display("TEST FAILED");
        $display("--------------------------------------------------------");
        $finish;
    end

endmodule
