// ============================================
// AXI-Lite to APB Debug Test
// ============================================
// Minimal test to debug timing issues

class axi_lite_to_apb_debug_test extends axi_lite_to_apb_base_test;
    `uvm_component_utils(axi_lite_to_apb_debug_test)

    function new(string name = "axi_lite_to_apb_debug_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        // Don't raise objection - let the test end immediately
        // This tests if the basic UVM infrastructure works
        
        `uvm_info(get_type_name(), "Test starting (no delays, should end immediately)...", UVM_LOW)
        `uvm_info(get_type_name(), "Test complete!", UVM_LOW)
        
        // Note: Not raising/dropping objection means test ends immediately after all
        // components finish their run_phase initialization
    endtask

endclass
