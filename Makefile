# ──────────────────────────────────────────────────────────────
#  RGB Control - Makefile
#  Unified RGB lighting & fan controller for Linux
# ──────────────────────────────────────────────────────────────

PREFIX      ?= /usr/local
BINDIR      ?= $(PREFIX)/bin
UDEV_DIR    ?= /etc/udev/rules.d
SYSTEMD_DIR ?= /etc/systemd/system
MODULES_DIR ?= /etc/modules-load.d
PID_FILE    ?= /tmp/rgb-daemon.pid

SCRIPT      := rgb
SERVICE     := rgb-daemon.service
UDEV_RULES  := 99-rgb-control.rules
MODULES_CONF:= rgb-control.conf

# RGB defaults (override on command line)
COLOR       ?= red
HEX         ?=
FANS        ?=
SPEED       ?=
RGB         := $(BINDIR)/$(SCRIPT)

# Colors for pretty output
BOLD   := $(shell tput bold 2>/dev/null || true)
DIM    := $(shell tput dim 2>/dev/null || true)
CYAN   := $(shell tput setaf 6 2>/dev/null || true)
GREEN  := $(shell tput setaf 2 2>/dev/null || true)
YELLOW := $(shell tput setaf 3 2>/dev/null || true)
RED    := $(shell tput setaf 1 2>/dev/null || true)
MAGENTA:= $(shell tput setaf 5 2>/dev/null || true)
RESET  := $(shell tput sgr0 2>/dev/null || true)

# ──────────────────────────────────────────────────────────────
#  Default target
# ──────────────────────────────────────────────────────────────

.DEFAULT_GOAL := help

.PHONY: help install uninstall deps modules udev daemon-enable \
        daemon-disable daemon-start daemon-stop daemon-status \
        daemon-logs init status devices check lint clean \
        color off red green blue cyan magenta yellow orange purple pink white \
        fans fans-auto gui

# ──────────────────────────────────────────────────────────────
#  Help
# ──────────────────────────────────────────────────────────────

help:
	@echo ""
	@echo "  $(BOLD)$(CYAN)RGB Control$(RESET)  $(DIM)─  Unified RGB lighting & fan controller$(RESET)"
	@echo ""
	@echo "  $(BOLD)INSTALLATION$(RESET)"
	@echo "  $(GREEN)make install$(RESET)          Install everything (deps, modules, udev, script, service)"
	@echo "  $(GREEN)make uninstall$(RESET)        Remove script, service, udev rules, and module config"
	@echo ""
	@echo "  $(BOLD)RGB COLORS$(RESET)  $(DIM)─  set lighting across all devices$(RESET)"
	@echo "  $(RED)make red$(RESET)              Set all RGB to red         $(DIM)(also: green blue cyan magenta)$(RESET)"
	@echo "  $(YELLOW)make yellow$(RESET)           Set all RGB to yellow      $(DIM)(also: orange purple pink white)$(RESET)"
	@echo "  $(CYAN)make color COLOR=ff8800$(RESET)  Set RGB to any named or hex color"
	@echo "  $(DIM)make off$(RESET)              Turn off all RGB lighting"
	@echo ""
	@echo "  $(BOLD)FAN CONTROL$(RESET)"
	@echo "  $(GREEN)make fans SPEED=50$(RESET)    Set all fans to 50%%"
	@echo "  $(GREEN)make fans-auto$(RESET)        Set fans to automatic (temp-based curve)"
	@echo ""
	@echo "  $(BOLD)GUI$(RESET)"
	@echo "  $(CYAN)make gui$(RESET)             Launch visual control panel (color picker + fan slider)"
	@echo ""
	@echo "  $(BOLD)INSTALL INDIVIDUAL STEPS$(RESET)"
	@echo "  $(YELLOW)make deps$(RESET)            Install system packages (liquidctl, python, i2c-tools)"
	@echo "  $(YELLOW)make modules$(RESET)         Load i2c kernel modules and persist across reboots"
	@echo "  $(YELLOW)make udev$(RESET)            Install udev rules for non-root device access"
	@echo ""
	@echo "  $(BOLD)DAEMON$(RESET)  $(DIM)─  automatic temperature-based fan control$(RESET)"
	@echo "  $(MAGENTA)make daemon-enable$(RESET)   Enable and start the daemon on boot"
	@echo "  $(MAGENTA)make daemon-disable$(RESET)  Stop and disable the daemon"
	@echo "  $(MAGENTA)make daemon-start$(RESET)    Start the daemon now (without enabling on boot)"
	@echo "  $(MAGENTA)make daemon-stop$(RESET)     Stop the daemon now (without disabling on boot)"
	@echo "  $(MAGENTA)make daemon-status$(RESET)   Show daemon status"
	@echo "  $(MAGENTA)make daemon-logs$(RESET)     Follow live daemon logs"
	@echo ""
	@echo "  $(BOLD)DEVICE OPERATIONS$(RESET)"
	@echo "  $(CYAN)make init$(RESET)            Initialize all connected RGB devices"
	@echo "  $(CYAN)make status$(RESET)          Show temperatures, fan speeds, and device status"
	@echo "  $(CYAN)make devices$(RESET)         List all detected RGB devices"
	@echo ""
	@echo "  $(BOLD)DEVELOPMENT$(RESET)"
	@echo "  $(DIM)make check$(RESET)           Verify all dependencies are installed"
	@echo "  $(DIM)make lint$(RESET)            Run Python linter on the rgb script"
	@echo "  $(DIM)make clean$(RESET)           Remove Python cache files"
	@echo ""
	@echo "  $(BOLD)CONFIGURATION$(RESET)"
	@echo "  $(DIM)PREFIX$(RESET)      = $(PREFIX)"
	@echo "  $(DIM)BINDIR$(RESET)      = $(BINDIR)"
	@echo "  $(DIM)UDEV_DIR$(RESET)    = $(UDEV_DIR)"
	@echo "  $(DIM)SYSTEMD_DIR$(RESET) = $(SYSTEMD_DIR)"
	@echo ""
	@echo "  $(DIM)Override with:  make install PREFIX=/usr$(RESET)"
	@echo ""

# ──────────────────────────────────────────────────────────────
#  Full install / uninstall
# ──────────────────────────────────────────────────────────────

install: _require-root deps modules udev _install-script _install-service init
	@echo ""
	@echo "  $(BOLD)$(GREEN)Installation complete!$(RESET)"
	@echo ""
	@echo "  Quick start:"
	@echo "    $(CYAN)rgb red$(RESET)                Set all RGB to red"
	@echo "    $(CYAN)rgb blue --fans 50$(RESET)     Blue RGB + 50%% fans"
	@echo "    $(CYAN)rgb status$(RESET)             Show temps & fan speeds"
	@echo "    $(CYAN)rgb gui$(RESET)                Launch visual control panel"
	@echo ""
	@echo "  Enable auto fan control:"
	@echo "    $(CYAN)sudo systemctl enable --now rgb-daemon$(RESET)"
	@echo ""
	@echo "  $(DIM)You may need to log out or reboot for udev rules to take effect.$(RESET)"
	@echo ""

uninstall: _require-root daemon-disable
	@echo "$(BOLD)Removing rgb script...$(RESET)"
	rm -f $(BINDIR)/$(SCRIPT)
	@echo "$(BOLD)Removing systemd service...$(RESET)"
	rm -f $(SYSTEMD_DIR)/$(SERVICE)
	systemctl daemon-reload
	@echo "$(BOLD)Removing udev rules...$(RESET)"
	rm -f $(UDEV_DIR)/$(UDEV_RULES)
	udevadm control --reload-rules
	@echo "$(BOLD)Removing module config...$(RESET)"
	rm -f $(MODULES_DIR)/$(MODULES_CONF)
	@echo ""
	@echo "  $(BOLD)$(GREEN)Uninstall complete.$(RESET)"
	@echo "  $(DIM)Kernel modules still loaded until next reboot.$(RESET)"
	@echo ""

# ──────────────────────────────────────────────────────────────
#  Individual install steps
# ──────────────────────────────────────────────────────────────

deps: _require-root
	@echo "$(BOLD)Installing system dependencies...$(RESET)"
	pacman -S --noconfirm --needed liquidctl python i2c-tools

modules: _require-root
	@echo "$(BOLD)Loading i2c kernel modules...$(RESET)"
	modprobe i2c-dev 2>/dev/null || true
	modprobe i2c-piix4 2>/dev/null || true
	modprobe i2c-i801 2>/dev/null || true
	@echo "$(BOLD)Persisting modules across reboots...$(RESET)"
	@echo "i2c-dev" > $(MODULES_DIR)/$(MODULES_CONF)
	@if grep -q "AMD" /proc/cpuinfo 2>/dev/null; then \
		echo "i2c-piix4" >> $(MODULES_DIR)/$(MODULES_CONF); \
		echo "  $(DIM)Detected AMD CPU - added i2c-piix4$(RESET)"; \
	else \
		echo "i2c-i801" >> $(MODULES_DIR)/$(MODULES_CONF); \
		echo "  $(DIM)Detected Intel CPU - added i2c-i801$(RESET)"; \
	fi

udev: _require-root
	@echo "$(BOLD)Installing udev rules...$(RESET)"
	cp $(UDEV_RULES) $(UDEV_DIR)/
	udevadm control --reload-rules
	udevadm trigger
	@echo "  $(DIM)Rules installed to $(UDEV_DIR)/$(UDEV_RULES)$(RESET)"

_install-script:
	@echo "$(BOLD)Installing rgb command...$(RESET)"
	cp $(SCRIPT) $(BINDIR)/$(SCRIPT)
	chmod +x $(BINDIR)/$(SCRIPT)
	@echo "  $(DIM)Installed to $(BINDIR)/$(SCRIPT)$(RESET)"

_install-service:
	@echo "$(BOLD)Installing systemd service...$(RESET)"
	cp $(SERVICE) $(SYSTEMD_DIR)/
	systemctl daemon-reload
	@echo "  $(DIM)Installed to $(SYSTEMD_DIR)/$(SERVICE)$(RESET)"

# ──────────────────────────────────────────────────────────────
#  Daemon management
# ──────────────────────────────────────────────────────────────

daemon-enable: _require-root
	systemctl enable --now rgb-daemon
	@echo "  $(GREEN)Daemon enabled and started.$(RESET)"

daemon-disable: _require-root
	-systemctl stop rgb-daemon 2>/dev/null
	-systemctl disable rgb-daemon 2>/dev/null
	@echo "  $(YELLOW)Daemon stopped and disabled.$(RESET)"

daemon-start: _require-root
	systemctl start rgb-daemon
	@echo "  $(GREEN)Daemon started.$(RESET)"

daemon-stop: _require-root
	systemctl stop rgb-daemon
	@echo "  $(YELLOW)Daemon stopped.$(RESET)"

daemon-status:
	@systemctl status rgb-daemon --no-pager || true

daemon-logs:
	journalctl -u rgb-daemon -f

# ──────────────────────────────────────────────────────────────
#  RGB colors
# ──────────────────────────────────────────────────────────────

# Generic color target: make color COLOR=red  or  make color COLOR=ff8800
color:
ifdef HEX
	@$(RGB) set $(HEX) $(if $(FANS),--fans $(FANS))
else
	@$(RGB) $(COLOR) $(if $(FANS),--fans $(FANS))
endif

# Named color shortcuts
red green blue cyan magenta yellow orange purple pink white:
	@$(RGB) $@ $(if $(FANS),--fans $(FANS))

off:
	@$(RGB) off

# ──────────────────────────────────────────────────────────────
#  Fan control
# ──────────────────────────────────────────────────────────────

fans:
ifndef SPEED
	@echo ""
	@echo "  $(RED)$(BOLD)Error:$(RESET) Specify a speed."
	@echo "  Usage: $(CYAN)make fans SPEED=50$(RESET)   (0-100)"
	@echo "         $(CYAN)make fans-auto$(RESET)       (temperature-based)"
	@echo ""
	@exit 1
else
	@$(RGB) fans $(SPEED)
endif

fans-auto:
	@$(RGB) fans auto

# ──────────────────────────────────────────────────────────────
#  GUI
# ──────────────────────────────────────────────────────────────

gui:
	@$(RGB) gui

# ──────────────────────────────────────────────────────────────
#  Device operations
# ──────────────────────────────────────────────────────────────

init:
	@echo "$(BOLD)Initializing devices...$(RESET)"
	@if [ -n "$$SUDO_USER" ]; then \
		sudo -u "$$SUDO_USER" liquidctl initialize --pump-mode balanced 2>/dev/null || true; \
	else \
		liquidctl initialize --pump-mode balanced 2>/dev/null || true; \
	fi

status:
	@$(RGB) status

devices:
	@$(RGB) devices

# ──────────────────────────────────────────────────────────────
#  Development
# ──────────────────────────────────────────────────────────────

check:
	@echo "$(BOLD)Checking dependencies...$(RESET)"
	@echo ""
	@printf "  %-18s" "python3" && (command -v python3 >/dev/null 2>&1 && echo "$(GREEN)found$(RESET)" || echo "$(RED)missing$(RESET)")
	@printf "  %-18s" "liquidctl" && (command -v liquidctl >/dev/null 2>&1 && echo "$(GREEN)found$(RESET)" || echo "$(RED)missing$(RESET)")
	@printf "  %-18s" "openrgb" && (command -v openrgb >/dev/null 2>&1 && echo "$(GREEN)found$(RESET)" || echo "$(RED)missing$(RESET)")
	@printf "  %-18s" "i2cdetect" && (command -v i2cdetect >/dev/null 2>&1 && echo "$(GREEN)found$(RESET)" || echo "$(RED)missing$(RESET)")
	@printf "  %-18s" "sensors" && (command -v sensors >/dev/null 2>&1 && echo "$(GREEN)found$(RESET)" || echo "$(RED)missing$(RESET)")
	@echo ""
	@printf "  %-18s" "i2c-dev module" && (lsmod | grep -q i2c_dev 2>/dev/null && echo "$(GREEN)loaded$(RESET)" || echo "$(YELLOW)not loaded$(RESET)")
	@printf "  %-18s" "i2c-piix4 module" && (lsmod | grep -q i2c_piix4 2>/dev/null && echo "$(GREEN)loaded$(RESET)" || echo "$(DIM)not loaded$(RESET)")
	@printf "  %-18s" "i2c-i801 module" && (lsmod | grep -q i2c_i801 2>/dev/null && echo "$(GREEN)loaded$(RESET)" || echo "$(DIM)not loaded$(RESET)")
	@echo ""
	@printf "  %-18s" "udev rules" && ([ -f $(UDEV_DIR)/$(UDEV_RULES) ] && echo "$(GREEN)installed$(RESET)" || echo "$(YELLOW)not installed$(RESET)")
	@printf "  %-18s" "systemd service" && ([ -f $(SYSTEMD_DIR)/$(SERVICE) ] && echo "$(GREEN)installed$(RESET)" || echo "$(YELLOW)not installed$(RESET)")
	@printf "  %-18s" "rgb command" && ([ -x $(BINDIR)/$(SCRIPT) ] && echo "$(GREEN)installed$(RESET)" || echo "$(YELLOW)not installed$(RESET)")
	@echo ""

lint:
	@echo "$(BOLD)Linting rgb script...$(RESET)"
	python3 -m py_compile $(SCRIPT)
	@echo "  $(GREEN)Syntax OK$(RESET)"
	@if command -v ruff >/dev/null 2>&1; then \
		ruff check $(SCRIPT); \
	elif command -v flake8 >/dev/null 2>&1; then \
		flake8 $(SCRIPT); \
	else \
		echo "  $(DIM)Install ruff or flake8 for full linting$(RESET)"; \
	fi

clean:
	@echo "$(BOLD)Cleaning up...$(RESET)"
	rm -rf __pycache__
	find . -name "*.pyc" -delete 2>/dev/null || true
	@echo "  $(GREEN)Done.$(RESET)"

# ──────────────────────────────────────────────────────────────
#  Internal helpers
# ──────────────────────────────────────────────────────────────

_require-root:
	@if [ "$$(id -u)" -ne 0 ]; then \
		echo ""; \
		echo "  $(RED)$(BOLD)Error:$(RESET) This target requires root privileges."; \
		echo "  Run with: $(CYAN)sudo make $(MAKECMDGOALS)$(RESET)"; \
		echo ""; \
		exit 1; \
	fi
