# AXI-Lite to APB Verification Components

## Overview

This directory contains the UVM verification environment for the AXI-Lite to APB bridge, including the predictor (golden model) and scoreboard for automated checking.

## Architecture

```
┌─────────────────────────────────────────────────────────────────────┐
│                      UVM TEST ENVIRONMENT                           │
│                                                                     │
│  ┌─────────────────┐                    ┌─────────────────┐        │
│  │  AXI-Lite Agent │                    │    APB Agent    │        │
│  │    (MASTER)     │                    │    (SLAVE)      │        │
│  │                 │                    │                 │        │
│  │  ┌───────────┐  │    ┌─────────┐    │  ┌───────────┐  │        │
│  │  │  Driver   │──┼────┤   DUT   │────┼──│  Driver   │  │        │
│  │  └───────────┘  │    │ Bridge  │    │  │ (Responder)│  │        │
│  │  ┌───────────┐  │    └─────────┘    │  └───────────┘  │        │
│  │  │  Monitor  │  │                    │  ┌───────────┐  │        │
│  │  └─────┬─────┘  │                    │  │  Monitor  │  │        │
│  └────────┼────────┘                    └────────┬───────┘        │
│           │                                      │                 │
│           │ AXI-Lite Txn                         │ APB Txn         │
│           │                                      │ (Actual)        │
│           ↓                                      │                 │
│  ┌──────────────────────┐                       │                 │
│  │     PREDICTOR        │                       │                 │
│  │  (Golden Model)      │                       │                 │
│  │                      │                       │                 │
│  │  predict_apb() {     │                       │                 │
│  │    • Map addr        │                       │                 │
│  │    • Map prot        │                       │                 │
│  │    • Map data/strb   │                       │                 │
│  │    • Check decode    │                       │                 │
│  │    return expected   │                       │                 │
│  │  }                   │                       │                 │
│  └──────────┬───────────┘                       │                 │
│             │                                    │                 │
│             │ APB Txn (Expected)                 │                 │
│             └─────────────┬──────────────────────┘                 │
│                           ↓                                        │
│                  ┌────────────────────┐                            │
│                  │   SCOREBOARD       │                            │
│                  │                    │                            │
│                  │  compare() {       │                            │
│                  │    if (exp != act) │                            │
│                  │      ERROR         │                            │
│                  │  }                 │                            │
│                  └────────────────────┘                            │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

## Components

### 1. Predictor (`axi_lite_to_apb_predictor.sv`)

**Purpose:** Implements the "golden model" - predicts what APB transactions the bridge SHOULD generate for each AXI-Lite transaction.

**Type:** `uvm_subscriber #(axi_lite_transaction)`

**Key Functions:**
- `write(axi_lite_transaction)` - Automatically called when AXI-Lite monitor sends a transaction
- `predict_apb(axi_lite_transaction)` - Core prediction logic (the golden model)

**Prediction Logic:**
1. **Address Decode Check**
   - Verifies address is in valid APB range (`apb_base_addr` to `apb_end_addr`)
   - Out-of-range addresses expect decode error (no APB transaction)

2. **Protocol Conversion**
   ```systemverilog
   // Direct field mapping
   apb.paddr  = axi.addr (word-aligned)
   apb.pprot  = axi.prot  (1:1 mapping)
   apb.pwrite = axi.is_write()
   
   // For writes
   apb.pwdata = axi.wdata
   apb.pstrb  = axi.wstrb
   ```

3. **Special Cases**
   - Write with `wstrb == 0` → DUT returns OKAY without APB transaction
   - Invalid address → Decode error expected

**Configuration:**
- `apb_base_addr` - Default: 0x1000_0000
- `apb_end_addr` - Default: 0x1FFF_FFFF
- TODO: Make these configurable via config object

### 2. Scoreboard (`axi_lite_to_apb_scoreboard.sv`)

**Purpose:** Compares expected APB transactions (from predictor) with actual APB transactions (from DUT).

**Type:** `uvm_scoreboard`

**TLM Connections:**
- `expected_export` ← Connected to predictor
- `actual_export` ← Connected to APB monitor

**Comparison Fields:**
- ✓ `paddr` - Address
- ✓ `pprot` - Protection
- ✓ `pwrite` - Write enable
- ✓ `pwdata` - Write data (writes only)
- ✓ `pstrb` - Write strobe (writes only)
- ✓ `pslverr` - Error response

**Statistics Tracked:**
- Total comparisons
- Matches/mismatches
- Detailed breakdown by field type
- Pass rate percentage

**Operation:**
1. Receives transactions from both FIFOs
2. Compares field-by-field
3. Reports mismatches with detailed error messages
4. Final report in `report_phase()`

## Data Flow

### Normal Operation

1. **Test** starts AXI-Lite sequence
2. **AXI-Lite Driver** drives transaction on interface
3. **DUT** converts AXI-Lite → APB
4. **Monitors** capture transactions:
   - AXI-Lite Monitor → Predictor
   - APB Monitor → Scoreboard
5. **Predictor** generates expected APB transaction → Scoreboard
6. **Scoreboard** compares expected vs actual

### Transaction Correlation

The scoreboard uses **FIFO ordering** - assumes transactions complete in order:
- Expected transactions queued from predictor
- Actual transactions queued from monitor
- Compared in FIFO order (first-in, first-compared)

**This works because:**
- Bridge is non-pipelined by default (or predictably pipelined)
- APB is strictly ordered
- No out-of-order completion

## Configuration

### Address Range Configuration

Currently hardcoded in predictor. To change:

```systemverilog
// In predictor
bit [31:0] apb_base_addr = 32'hYOUR_BASE;
bit [31:0] apb_end_addr  = 32'hYOUR_END;
```

**TODO:** Create a proper config object:
```systemverilog
class axi_lite_to_apb_config extends uvm_object;
    bit [31:0] apb_base_addr;
    bit [31:0] apb_end_addr;
    // ... other config
endclass
```

## Usage Example

### In Environment

```systemverilog
class axi_lite_to_apb_env extends uvm_env;
    axi_lite_to_apb_predictor  predictor;
    axi_lite_to_apb_scoreboard scoreboard;
    
    function void build_phase(uvm_phase phase);
        predictor  = axi_lite_to_apb_predictor::type_id::create("predictor", this);
        scoreboard = axi_lite_to_apb_scoreboard::type_id::create("scoreboard", this);
    endfunction
    
    function void connect_phase(uvm_phase phase);
        // Connect the verification chain
        axi_lite_agt.ap.connect(predictor.analysis_export);
        predictor.apb_ap.connect(scoreboard.expected_export);
        apb_agt.ap.connect(scoreboard.actual_export);
    endfunction
endclass
```

## Debugging

### Verbosity Levels

- `UVM_LOW` - Final reports only
- `UVM_MEDIUM` - Per-transaction match/mismatch summary
- `UVM_HIGH` - Full transaction dumps

### Common Issues

1. **"Unexpected APB transaction"**
   - Check if predictor is receiving AXI-Lite transactions
   - Verify monitor connections

2. **"MISMATCH: Address"**
   - Check address alignment
   - Verify address decode configuration

3. **"MISMATCH: Data"**
   - Verify byte lane alignment
   - Check strobe handling

## Future Enhancements

### Short Term
- [ ] Add configurable address decode rules
- [ ] Support multiple APB slaves (array of address ranges)
- [ ] Add timeout checking for hung transactions

### Medium Term
- [ ] Add golden model for read data checking (with memory model)
- [ ] Support for pipelined configurations
- [ ] Transaction ID tagging for out-of-order support

### Long Term
- [ ] Separate golden model class (Option 2 from architecture doc)
- [ ] DPI-C implementation for complex transformations
- [ ] Performance counters and latency tracking

## Testing the Golden Model

The predictor implements your understanding of the spec. To verify it's correct:

1. **Read the specs:**
   - AXI4-Lite Protocol Specification
   - APB4 Protocol Specification
   - Bridge RTL documentation

2. **Directed tests:**
   - Test with known inputs/outputs
   - Verify edge cases (boundaries, errors)

3. **Code review:**
   - Have someone review against spec
   - Check for common pitfalls

4. **Start simple:**
   - Basic read/write first
   - Add complexity gradually

## Files in This Directory

- `axi_lite_to_apb_env.sv` - Top-level environment
- `axi_lite_to_apb_predictor.sv` - Golden model
- `axi_lite_to_apb_scoreboard.sv` - Checker
- `axi_lite_to_apb_env_pkg.sv` - Package wrapper
- `axi_lite_to_apb_virtual_sequencer.sv` - Virtual sequencer (TODO)
- `axi_lite_to_apb_coverage.sv` - Coverage collector (TODO)
- `axi_lite_to_apb_golden_model.sv` - Separate model class (OPTIONAL)

## References

- **UVM Cookbook:** Section on scoreboards and predictors
- **DVCon Papers:** Protocol bridge verification methodologies
- **AXI Spec:** Chapter on AXI-Lite protocol
- **APB Spec:** Chapter on APB4 protocol

---

**Author:** Implementation based on UVM best practices  
**Date:** February 2026  
**Status:** ✅ Predictor and Scoreboard implemented and connected
