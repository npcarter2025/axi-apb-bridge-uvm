// ============================================
// AXI-Lite to APB Sanity Test
// ============================================
// Simple sanity test to verify basic functionality
// Runs a directed sequence with known values

class axi_lite_to_apb_sanity_test extends axi_lite_to_apb_base_test;
    `uvm_component_utils(axi_lite_to_apb_sanity_test)

    // ============================================
    // Constructor
    // ============================================
    function new(string name = "axi_lite_to_apb_sanity_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // ============================================
    // Run Phase
    // ============================================
    task run_phase(uvm_phase phase);
        axi_lite_directed_seq axi_seq;
        apb_slave_seq apb_seq;

        phase.raise_objection(this, "Starting sanity test");

        `uvm_info(get_type_name(), "\n*** STARTING SANITY TEST ***", UVM_LOW)

        // Wait for reset to complete (simple time-based wait)
        `uvm_info(get_type_name(), "Waiting for reset...", UVM_LOW)
        #100ns;  // Reset should be done by now
        `uvm_info(get_type_name(), "Starting sequences...", UVM_LOW)

        // Start APB slave sequence in background (runs forever)
        fork
            begin
                `uvm_info(get_type_name(), "Starting APB slave sequence", UVM_LOW)
                apb_seq = apb_slave_seq::type_id::create("apb_seq");
                apb_seq.start(env.apb_agt.sequencer);
            end
        join_none
        
        // Give APB sequence time to initialize
        #100ns;
        
        // Run AXI-Lite directed sequence (finite)
        `uvm_info(get_type_name(), "Starting AXI-Lite directed sequence", UVM_LOW)
        axi_seq = axi_lite_directed_seq::type_id::create("axi_seq");
        axi_seq.start(env.axi_lite_agt.sequencer);

        // Wait for transactions to complete
        `uvm_info(get_type_name(), "Waiting for transactions to complete...", UVM_LOW)
        #5us;

        `uvm_info(get_type_name(), "\n*** SANITY TEST COMPLETE ***", UVM_LOW)

        phase.drop_objection(this, "Sanity test finished");
    endtask

endclass
