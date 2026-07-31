TARGET  = awaylock
SOURCE  = awaylock.swift

SWIFTC  = xcrun swiftc
SWIFTFLAGS = -O -o $(TARGET)

all: $(TARGET)

$(TARGET): $(SOURCE)
	$(SWIFTC) $(SWIFTFLAGS) $(SOURCE)

run: $(TARGET)
	./$(TARGET)

clean:
	rm -f $(TARGET)

.PHONY: all run clean
