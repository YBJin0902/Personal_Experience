APP = cnn-dma-test

# Add any other object files to this list below
APP_OBJS = cnn-dma-test.o

# Video mode starts the ffmpeg executable at runtime and consumes a PPM pipe;
# no libav development libraries are linked into this application.

all: build

build: $(APP)

$(APP): $(APP_OBJS)
	$(CC) -o $@ $(APP_OBJS) $(LDFLAGS) $(LDLIBS) -ljpeg -lraw
clean:
	rm -f $(APP) *.o