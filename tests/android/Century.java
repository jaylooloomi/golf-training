package com.jaylooloomi.fairway;
import java.nio.ByteBuffer;
import java.nio.channels.Channels;

// Feed the production JNI function decoded, limited-range Y without resetting at impacts.
public class Century {
  public static void main(String[] args) throws Exception {
    System.load(new java.io.File(args[0]).getAbsolutePath());
    int fps=Integer.parseInt(args[1]), width=args.length>2?Integer.parseInt(args[2]):1080, height=args.length>3?Integer.parseInt(args[3]):1920;
    var channel=Channels.newChannel(System.in);
    var buffer=ByteBuffer.allocateDirect(width*height);
    var app=new MainActivity();
    long handle=app.openTrack(width,height), total=0;
    if(handle==0) throw new AssertionError("open");
    int frames=0;
    float[] xy=new float[2];
    while(true){
      buffer.clear();
      while(buffer.hasRemaining() && channel.read(buffer)!=-1){}
      if(buffer.position()==0)break;
      if(buffer.hasRemaining())throw new AssertionError("partial frame");
      buffer.flip();
      long start=System.nanoTime();
      int status=app.frame(handle,buffer,width,0,false,frames/(double)fps,xy);
      total+=System.nanoTime()-start;
      if(status<0)throw new AssertionError("bad frame");
      if(status==2)System.out.println("hit "+frames);
      frames++;
    }
    app.closeTrack(handle);
    System.out.println("end "+frames+" "+total/1e6);
  }
}
