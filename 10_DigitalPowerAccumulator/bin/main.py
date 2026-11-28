import collections
import serial
import matplotlib.pyplot as plt
import matplotlib.animation as animation

# --- Configuration ---
SERIAL_PORT = "COM4"       # Change to your USB-UART port (e.g., "/dev/ttyUSB0")
BAUD_RATE   = 115200
WINDOW_SIZE = 500          # Number of samples visible on screen (~0.5 s at 1 kSPS)
SYNC_BYTE   = 0xAA

ser = serial.Serial(SERIAL_PORT, BAUD_RATE, timeout=0.05)
power_buf = collections.deque([0] * WINDOW_SIZE, maxlen=WINDOW_SIZE)

fig, ax = plt.subplots(figsize=(10, 4))
line, = ax.plot(range(WINDOW_SIZE), power_buf, color="#007acc", linewidth=1.5)
ax.set_ylim(0, 80000)      # Full-scale range: 0 to 74,433 mW
ax.set_xlim(0, WINDOW_SIZE - 1)
ax.set_title("DE10-Standard Real-Time Power Scope")
ax.set_xlabel("Sample")
ax.set_ylabel("Instantaneous Power (mW)")
ax.grid(True, linestyle="--", alpha=0.5)
readout_text = ax.text(0.02, 0.92, "Power: 0 mW", transform=ax.transAxes,
                       fontsize=11, fontweight="bold")

def read_frames():
    """Synchronize on 0xAA header and unpack 3-byte big-endian power values."""
    latest_mw = None
    while ser.in_waiting >= 4:
        b0 = ser.read(1)
        if not b0:
            break
        if b0[0] == SYNC_BYTE:
            payload = ser.read(3)
            if len(payload) == 3:
                # Reconstruct 17-bit power in mW (Byte1 <= 0x01 validates alignment)
                if payload[0] <= 0x01:
                    power_mw = (payload[0] << 16) | (payload[1] << 8) | payload[2]
                    power_buf.append(power_mw)
                    latest_mw = power_mw
    return latest_mw

def update(_frame):
    latest = read_frames()
    line.set_ydata(power_buf)
    if latest is not None:
        readout_text.set_text(f"Power: {latest:,} mW ({latest / 1000.0:.3f} W)")
    return line, readout_text

ani = animation.FuncAnimation(fig, update, interval=20, blit=True, cache_frame_data=False)
plt.tight_layout()
plt.show()
ser.close()