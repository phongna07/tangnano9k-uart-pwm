# Tang Nano 9K - PWM control over UART
# Usage (run from Git Bash on Windows):
#   make sim            run all testbenches (fails if any testbench does not print PASS)
#   make sim-uart_rx    run a single testbench (tb/tb_uart_rx.v)
#   make wave-uart_rx   run one testbench and open its waveform in GTKWave
#   make build          synthesize, place & route, pack -> build/top.fs
#   make report         print LUT usage and max frequency from the last build
#   make prog           load bitstream into SRAM (lost on power off)
#   make flash          write bitstream to flash (kept after power off)
#   make example-NAME   build examples/NAME and load it into SRAM
#   make clean          remove build/

TOP    := top
DEVICE := GW1NR-LV9QN88PC6/I5
FAMILY := GW1N-9C
FREQ   := 27
CST    := constraints/tangnano9k.cst
BOARD  := tangnano9k

RTL    := $(wildcard rtl/*.v)
TBS    := $(patsubst tb/tb_%.v,%,$(wildcard tb/tb_*.v))
B      := build

.PHONY: all sim build report prog flash clean

all: sim build

# ---------------------------------------------------------------- simulation
sim: $(addprefix sim-,$(TBS))
	@echo "All testbenches passed: $(TBS)"

sim-%: tb/tb_%.v $(RTL)
	@mkdir -p $(B)
	iverilog -g2012 -Wall -s tb_$* -o $(B)/tb_$*.vvp $< $(RTL)
	cd $(B) && vvp -n tb_$*.vvp | tee tb_$*.log
	@grep -q PASS $(B)/tb_$*.log && ! grep -q FAIL $(B)/tb_$*.log \
	  || { echo "*** tb_$* FAILED ***"; exit 1; }

# Loads docs/waveforms/<name>.gtkw (signals + zoom) when it exists.
wave-%: sim-%
	gtkwave $(B)/tb_$*.vcd $(wildcard docs/waveforms/$*.gtkw) &

# ---------------------------------------------------------------- FPGA build
build: $(B)/$(TOP).fs

$(B)/$(TOP).json: $(RTL)
	@mkdir -p $(B)
	yosys -q -l $(B)/yosys.log -p "read_verilog $(RTL); synth_gowin -top $(TOP) -json $@"

$(B)/pnr.json: $(B)/$(TOP).json $(CST)
	nextpnr-himbaechel --json $< --write $@ --device $(DEVICE) \
	  --vopt family=$(FAMILY) --vopt cst=$(CST) --freq $(FREQ) \
	  -l $(B)/nextpnr.log

$(B)/$(TOP).fs: $(B)/pnr.json
	gowin_pack -d $(FAMILY) -o $@ $<

# nextpnr prints Max frequency twice (before and after routing): keep the last.
report:
	@grep "LUT4:" $(B)/nextpnr.log | tail -n 1
	@grep "Max frequency" $(B)/nextpnr.log | tail -n 1

prog: $(B)/$(TOP).fs
	openFPGALoader -b $(BOARD) $<

flash: $(B)/$(TOP).fs
	openFPGALoader -b $(BOARD) -f $<

# ---------------------------------------------------------------- examples
# make example-breathing   build examples/breathing and load it into SRAM
# Top module = folder name; uses examples/<name>/<name>.cst and rtl/*.v.
# Testbenches inside examples/ (tb_*.v) are not synthesized.
example-%:
	@mkdir -p $(B)/$*
	yosys -q -l $(B)/$*/yosys.log -p "read_verilog \
	  $(filter-out examples/$*/tb_%,$(wildcard examples/$*/*.v)) $(RTL); \
	  synth_gowin -top $* -json $(B)/$*/$*.json"
	nextpnr-himbaechel --json $(B)/$*/$*.json --write $(B)/$*/pnr.json \
	  --device $(DEVICE) --vopt family=$(FAMILY) \
	  --vopt cst=examples/$*/$*.cst --freq $(FREQ) -l $(B)/$*/nextpnr.log
	gowin_pack -d $(FAMILY) -o $(B)/$*/$*.fs $(B)/$*/pnr.json
	openFPGALoader -b $(BOARD) $(B)/$*/$*.fs

# ---------------------------------------------------------------- misc
# Note: build/ is created with `mkdir -p` inside the recipes instead of an
# order-only `| build` prerequisite, because `build` is also a phony target
# (the FPGA build) and make would run synthesis before every simulation.
clean:
	rm -rf $(B)
