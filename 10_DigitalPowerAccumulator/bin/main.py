import collections
import serial
import matplotlib.pyplot as plt
import matplotlib.animation as animation

# --- Configuration ---
SERIAL_PORT = "COM4"       # Change to your USB-UART port (e.g., "/dev/ttyUSB0")
BAUD_RATE   = 115200
WINDOW_SIZE = 500          # Number of samples visible on screen (~0.5 s at 1,010 fps)
SYNC_BYTE   = 0xAA
MAX_17BIT   = 131071       # 17-bit unsigned ALU output ceiling (0 .. 131,071)

ser = serial.Serial(SERIAL_PORT, BAUD_RATE, timeout=0.05)
ser.reset_input_buffer()   # Flush stale bytes on startup

data_buf = collections.deque([0] * WINDOW_SIZE, maxlen=WINDOW_SIZE)

fig, ax = plt.subplots(figsize=(10, 4))
line, = ax.plot(range(WINDOW_SIZE), data_buf, color="#007acc", linewidth=1.5)
ax.set_ylim(0, 5000)       # Auto-scales dynamically to fit mV, mA, or mW
ax.set_xlim(0, WINDOW_SIZE - 1)
ax.set_title("DE10-Standard Real-Time Power & Telemetry Scope (R_shunt = 0.0733 Ω)")
ax.set_xlabel("Sample (~1,010 Hz)")
ax.set_ylabel("Value (mW / mA / mV)")
ax.grid(True, linestyle="--", alpha=0.5)

readout_text = ax.text(
    0.02, 0.92, "Value: 0", transform=ax.transAxes,
    fontsize=11, fontweight="bold",
    bbox=dict(boxstyle="round,pad=0.3", facecolor="white", alpha=0.8)
)

def read_frames():
    """Synchronize on 0xAA header and unpack 17-bit big-endian telemetry values."""
    latest_val = None
    while ser.in_waiting >= 4:
        b0 = ser.read(1)
        if not b0:
            break
        if b0[0] == SYNC_BYTE:
            payload = ser.read(3)
            if len(payload) == 3 and payload[0] <= 0x01:
                val = (payload[0] << 16) | (payload[1] << 8) | payload[2]
                data_buf.append(val)
                latest_val = val
    return latest_val

def update(_frame):
    latest = read_frames()
    line.set_ydata(data_buf)

    if latest is not None:
        # Dynamic Y-axis scaling with 15% headroom (capped at 17-bit max = 131,071)
        peak = max(data_buf)
        top = min(MAX_17BIT, max(100, int(peak * 1.15)))
        if abs(ax.get_ylim()[1] - top) > top * 0.05:
            ax.set_ylim(0, top)
            fig.canvas.draw_idle()

        readout_text.set_text(f"Latest: {latest:,}  ({latest / 1000.0:.3f} W / A / V)")
        print(f"\rReceived: {latest:6d} ({latest / 1000.0:7.3f})", end="", flush=True)

    return line, readout_text

ani = animation.FuncAnimation(fig, update, interval=20, blit=False, cache_frame_data=False)
plt.tight_layout()
try:
    plt.show()
finally:
    ser.close()
    print("\nSerial port closed.")