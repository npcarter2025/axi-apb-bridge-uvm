// ============================================
// AXI-Lite to APB Predictor
// ============================================
// Converts AXI-Lite transactions into expected APB transactions
// This implements the "golden model" - what we EXPECT the bridge to do

`ifndef AXI_LITE_TO_APB_PREDICTOR_SV
`define AXI_LITE_TO_APB_PREDICTOR_SV

class axi_lite_to_apb_predictor extends uvm_subscriber #(axi_lite_pkg::axi_lite_transaction);
    `uvm_component_utils(axi_lite_to_apb_predictor)

    // ============================================
    // Analysis Port - Sends predicted APB transactions to scoreboard
    // ============================================
    uvm_analysis_port #(apb_pkg::apb_transaction) apb_ap;

    // ============================================
    // Configuration - Address decode rules
    // ============================================
    // TODO: Make these configurable via config object
    bit [31:0] apb_base_addr = 32'h1000_0000;  // Default APB address range start
    bit [31:0] apb_end_addr  = 32'h1FFF_FFFF;  // Default APB address range end
    
    // Statistics
    int unsigned predictions_made = 0;
    int unsigned decode_errors = 0;

    // ============================================
    // Constructor
    // ============================================
    function new(string name = "axi_lite_to_apb_predictor", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // ============================================
    // Build Phase
    // ============================================
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        apb_ap = new("apb_ap", this);
        `uvm_info(get_type_name(), "Predictor build phase complete", UVM_MEDIUM)
    endfunction

    // ============================================
    // Write Method - Called when AXI-Lite monitor sends a transaction
    // ============================================
    // This is the main prediction function
    function void write(axi_lite_pkg::axi_lite_transaction axi_txn);
        apb_pkg::apb_transaction apb_txn;
        
        `uvm_info(get_type_name(), 
                  $sformatf("Received AXI-Lite transaction:\n%s", axi_txn.sprint()),
                  UVM_HIGH)
        
        // Predict expected APB transaction
        apb_txn = predict_apb(axi_txn);
        
        predictions_made++;
        
        `uvm_info(get_type_name(),
                  $sformatf("Predicted APB transaction:\n%s", apb_txn.sprint()),
                  UVM_HIGH)
        
        // Send to scoreboard
        apb_ap.write(apb_txn);
    endfunction

    // ============================================
    // Prediction Function - THE GOLDEN MODEL
    // ============================================
    // This implements what we EXPECT the bridge to do
    function apb_pkg::apb_transaction predict_apb(axi_lite_pkg::axi_lite_transaction axi_txn);
        apb_pkg::apb_transaction apb_txn;
        bit addr_in_range;
        
        // Create new APB transaction
        apb_txn = apb_pkg::apb_transaction::type_id::create("predicted_apb_txn");
        
        // ============================================
        // ADDRESS DECODE CHECK
        // ============================================
        // Check if AXI address is in valid APB slave range
        addr_in_range = (axi_txn.addr >= apb_base_addr) && (axi_txn.addr <= apb_end_addr);
        
        if (!addr_in_range) begin
            decode_errors++;
            `uvm_warning(get_type_name(),
                        $sformatf("Address 0x%08h out of APB range [0x%08h:0x%08h] - decode error expected",
                                  axi_txn.addr, apb_base_addr, apb_end_addr))
            
            // For decode error, DUT should return DECERR on AXI side
            // and NOT generate an APB transaction
            // We still create a "dummy" transaction to track this in scoreboard
            apb_txn.access_type = axi_txn.is_read() ? apb_pkg::apb_transaction::READ : 
                                                       apb_pkg::apb_transaction::WRITE;
            apb_txn.paddr = axi_txn.addr;
            apb_txn.pslverr = 1'b1;  // Mark as error case
            return apb_txn;
        end
        
        // ============================================
        // VALID TRANSACTION - PREDICT PROTOCOL CONVERSION
        // ============================================
        
        // Address mapping (direct pass-through for simple bridge)
        // Note: DUT aligns address, but we predict the aligned address
        apb_txn.paddr = {axi_txn.addr[31:2], 2'b00};  // Word-aligned
        
        // Protection signal mapping (direct 1:1 mapping per spec)
        apb_txn.pprot = axi_txn.prot;
        
        // Access type
        apb_txn.access_type = axi_txn.is_read() ? apb_pkg::apb_transaction::READ : 
                                                   apb_pkg::apb_transaction::WRITE;
        apb_txn.pwrite = axi_txn.is_write() ? 1'b1 : 1'b0;
        
        // ============================================
        // WRITE-SPECIFIC FIELDS
        // ============================================
        if (axi_txn.is_write()) begin
            apb_txn.pwdata = axi_txn.wdata;
            apb_txn.pstrb  = axi_txn.wstrb;
            
            // Special case: if all strobes are 0, DUT returns OKAY without APB transaction
            if (axi_txn.wstrb == 4'h0) begin
                `uvm_info(get_type_name(),
                         "Write with wstrb=0 - DUT returns OKAY without APB transaction",
                         UVM_MEDIUM)
                apb_txn.pslverr = 1'b1;  // Mark as special case
                return apb_txn;
            end
        end else begin
            // Read transaction
            apb_txn.pwdata = 32'h0;
            apb_txn.pstrb  = 4'h0;
        end
        
        // ============================================
        // EXPECTED RESPONSE
        // ============================================
        // For valid transactions in range, we expect OKAY response
        apb_txn.pslverr = 1'b0;
        
        // Note: We don't predict prdata for reads - that comes from the slave
        // The scoreboard will only check control signals, not read data
        
        return apb_txn;
    endfunction

    // ============================================
    // Report Phase
    // ============================================
    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        
        `uvm_info(get_type_name(), 
                  $sformatf("\n=== Predictor Statistics ===\n" +
                            "  Predictions made:  %0d\n" +
                            "  Decode errors:     %0d\n" +
                            "============================",
                            predictions_made, decode_errors),
                  UVM_LOW)
    endfunction

endclass

`endif // AXI_LITE_TO_APB_PREDICTOR_SV
