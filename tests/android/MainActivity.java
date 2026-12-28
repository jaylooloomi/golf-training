package com.jaylooloomi.fairway;
import java.nio.*;
public class MainActivity {
 native long openTrack(int w,int h);
 native int frame(long s,ByteBuffer b,int stride,int angle,boolean full,double t,float[] xy);
 native void closeTrack(long s);
 public static void main(String[] args)throws Exception{
 System.load(new java.io.File(".build/libflight.so").getAbsolutePath());
 var app=new MainActivity();
 long s=app.openTrack(1080,1920);
 int angle=Integer.parseInt(args[0]),stride=(angle%180==0?1080:1920)+16;
 var bytes=new byte[stride*(angle%180==0?1920:1080)];
 var buffer=ByteBuffer.allocateDirect(bytes.length);
 float[] xy=new float[2];
 int n=0;
 while(System.in.readNBytes(bytes,0,bytes.length)==bytes.length){
 buffer.clear().put(bytes).flip();
 int state=app.frame(s,buffer,stride,angle,false,Math.round(n*1000000./120)/1e6,xy);
 if(state!=0) System.out.println(n+" "+state+" "+xy[0]*1080+" "+xy[1]*1920);
 n++;
 }
 app.closeTrack(s);
 }
}
