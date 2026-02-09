// ============================================
// AXI-Lite to APB Scoreboard
// ============================================
// Compares expected APB transactions (from predictor) with
// actual APB transactions (from APB monitor)

`ifndef AXI_LITE_TO_APB_SCOREBOARD_SV
`define AXI_LITE_TO_APB_SCOREBOARD_SV

class axi_lite_to_apb_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(axi_lite_to_apb_scoreboard)

    // ============================================
    // TLM Analysis Exports - Connections from outside
    // ============================================
    uvm_analysis_export #(apb_pkg::apb_transaction) expected_export;  // From predictor
    uvm_analysis_export #(apb_pkg::apb_transaction) actual_export;    // From APB monitor

    // ============================================
    // TLM Analysis FIFOs - Internal buffering
    // ============================================
    uvm_tlm_analysis_fifo #(apb_pkg::apb_transaction) expected_fifo;
    uvm_tlm_analysis_fifo #(apb_pkg::apb_transaction) actual_fifo;

    // ============================================
    // Statistics
    // ============================================
    int unsigned comparisons_made = 0;
    int unsigned num_matches = 0;
    int unsigned num_mismatches = 0;
    
    // Detailed mismatch tracking
    int unsigned addr_mismatches = 0;
    int unsigned data_mismatches = 0;
    int unsigned strb_mismatches = 0;
    int unsigned prot_mismatches = 0;
    int unsigned error_mismatches = 0;

    // ============================================
    // Constructor
    // ============================================
    function new(string name = "axi_lite_to_apb_scoreboard", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // ============================================
    // Build Phase
    // ============================================
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        
        // Create TLM components
        expected_export = new("expected_export", this);
        actual_export   = new("actual_export", this);
        expected_fifo   = new("expected_fifo", this);
        actual_fifo     = new("actual_fifo", this);
        
        `uvm_info(get_type_name(), "Scoreboard build phase complete", UVM_MEDIUM)
    endfunction

    // ============================================
    // Connect Phase
    // ============================================
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        
        // Connect exports to FIFOs
        expected_export.connect(expected_fifo.analysis_export);
        actual_export.connect(actual_fifo.analysis_export);
        
        `uvm_info(get_type_name(), "Scoreboard connect phase complete", UVM_MEDIUM)
    endfunction

    // ============================================
    // Run Phase - Main comparison loop
    // ============================================
    task run_phase(uvm_phase phase);
        apb_pkg::apb_transaction expected_txn, actual_txn;
        
        `uvm_info(get_type_name(), "Scoreboard run phase started", UVM_MEDIUM)
        
        forever begin
            // Check if transactions are available (non-blocking)
            // If not, wait a bit and try again - this allows time to advance!
            if (expected_fifo.try_get(expected_txn) && actual_fifo.try_get(actual_txn)) begin
                // Both transactions available - compare them
                compare_transactions(expected_txn, actual_txn);
            end else begin
                // No transactions ready - wait a bit before checking again
                // This is CRITICAL - it allows simulation time to advance!
                #10ns;
            end
        end
    endtask

    // ============================================
    // Compare Transactions
    // ============================================
    function void compare_transactions(apb_pkg::apb_transaction expected, 
                                       apb_pkg::apb_transaction actual);
        bit match = 1'b1;
        string mismatch_msg = "";
        
        comparisons_made++;
        
        `uvm_info(get_type_name(),
                  $sformatf("\n=== Comparison #%0d ===\nExpected:\n%s\nActual:\n%s",
                            comparisons_made, expected.sprint(), actual.sprint()),
                  UVM_HIGH)
        
        // ============================================
        // COMPARE FIELDS
        // ============================================
        
        // Address
        if (expected.paddr !== actual.paddr) begin
            match = 1'b0;
            addr_mismatches++;
            mismatch_msg = {mismatch_msg, 
                           $sformatf("  [ADDR] Expected: 0x%08h, Actual: 0x%08h\n", 
                                     expected.paddr, actual.paddr)};
        end
        
        // Protection
        if (expected.pprot !== actual.pprot) begin
            match = 1'b0;
            prot_mismatches++;
            mismatch_msg = {mismatch_msg,
                           $sformatf("  [PROT] Expected: 0x%0h, Actual: 0x%0h\n",
                                     expected.pprot, actual.pprot)};
        end
        
        // Access type (read vs write)
        if (expected.pwrite !== actual.pwrite) begin
            match = 1'b0;
            mismatch_msg = {mismatch_msg,
                           $sformatf("  [PWRITE] Expected: %0b, Actual: %0b\n",
                                     expected.pwrite, actual.pwrite)};
        end
        
        // ============================================
        // WRITE-SPECIFIC COMPARISONS
        // ============================================
        if (expected.is_write() && actual.is_write()) begin
            // Write data
            if (expected.pwdata !== actual.pwdata) begin
                match = 1'b0;
                data_mismatches++;
                mismatch_msg = {mismatch_msg,
                               $sformatf("  [WDATA] Expected: 0x%08h, Actual: 0x%08h\n",
                                         expected.pwdata, actual.pwdata)};
            end
            
            // Write strobe
            if (expected.pstrb !== actual.pstrb) begin
                match = 1'b0;
                strb_mismatches++;
                mismatch_msg = {mismatch_msg,
                               $sformatf("  [STRB] Expected: 0x%h, Actual: 0x%h\n",
                                         expected.pstrb, actual.pstrb)};
            end
        end
        
        // ============================================
        // ERROR RESPONSE COMPARISON
        // ============================================
        if (expected.pslverr !== actual.pslverr) begin
            match = 1'b0;
            error_mismatches++;
            mismatch_msg = {mismatch_msg,
                           $sformatf("  [ERROR] Expected: %s, Actual: %s\n",
                                     expected.pslverr ? "ERROR" : "OKAY",
                                     actual.pslverr ? "ERROR" : "OKAY")};
        end
        
        // ============================================
        // REPORT RESULTS
        // ============================================
        if (match) begin
            num_matches++;
            `uvm_info(get_type_name(),
                     $sformatf("✓ MATCH #%0d: %s addr=0x%08h",
                               comparisons_made, 
                               expected.is_write() ? "WRITE" : "READ",
                               expected.paddr),
                     UVM_MEDIUM)
        end else begin
            num_mismatches++;
            `uvm_error(get_type_name(),
                      $sformatf("✗ MISMATCH #%0d:\n%s", comparisons_made, mismatch_msg))
        end
    endfunction

    // ============================================
    // Check Phase - Verify FIFOs are empty
    // ============================================
    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        
        // Check if there are unmatched transactions
        if (expected_fifo.used() > 0) begin
            `uvm_error(get_type_name(),
                      $sformatf("%0d expected transactions not matched!", 
                                expected_fifo.used()))
        end
        
        if (actual_fifo.used() > 0) begin
            `uvm_error(get_type_name(),
                      $sformatf("%0d actual transactions not matched!",
                                actual_fifo.used()))
        end
    endfunction

    // ============================================
    // Report Phase - Final statistics
    // ============================================
    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        
        `uvm_info(get_type_name(),
                  $sformatf("\n" +
                            "=======================================================\n" +
                            "            SCOREBOARD FINAL REPORT                    \n" +
                            "=======================================================\n" +
                            "  Total Comparisons:     %0d\n" +
                            "  Matches:               %0d\n" +
                            "  Mismatches:            %0d\n" +
                            "-------------------------------------------------------\n" +
                            "  Detailed Mismatch Breakdown:\n" +
                            "    Address mismatches:  %0d\n" +
                            "    Data mismatches:     %0d\n" +
                            "    Strobe mismatches:   %0d\n" +
                            "    Prot mismatches:     %0d\n" +
                            "    Error mismatches:    %0d\n" +
                            "-------------------------------------------------------\n" +
                            "  Pass Rate:             %.2f%%\n" +
                            "=======================================================",
                            comparisons_made,
                            num_matches,
                            num_mismatches,
                            addr_mismatches,
                            data_mismatches,
                            strb_mismatches,
                            prot_mismatches,
                            error_mismatches,
                            comparisons_made > 0 ? (real'(num_matches) / real'(comparisons_made) * 100.0) : 0.0),
                  UVM_LOW)
        
        // Final pass/fail
        if (num_mismatches > 0) begin
            `uvm_error(get_type_name(), "TEST FAILED - Mismatches detected!")
        end else if (comparisons_made == 0) begin
            `uvm_warning(get_type_name(), "No comparisons made!")
        end else begin
            `uvm_info(get_type_name(), "TEST PASSED - All transactions matched!", UVM_LOW)
        end
    endfunction

endclass

`endif // AXI_LITE_TO_APB_SCOREBOARD_SV
