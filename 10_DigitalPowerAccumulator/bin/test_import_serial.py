import serial
ser = serial.Serial("COM4", 115200, timeout=1) # Match your COM port
data = ser.read(20)
print("Received:", [hex(b) for b in data])
ser.close()