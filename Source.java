package qa.field;
import android.net.Uri;
import android.content.*;
import android.database.*;
import android.content.res.AssetFileDescriptor;
public class Source extends ContentProvider {
 public boolean onCreate(){return true;}
 public String getType(Uri u){return "video/mp4";}
 public Cursor query(Uri u,String[] p,String s,String[] a,String o){
   MatrixCursor c=new MatrixCursor(new String[]{"_display_name"});
   c.addRow(new Object[]{u.getLastPathSegment()});
   return c;
 }
 public AssetFileDescriptor openAssetFile(Uri u,String mode)throws java.io.FileNotFoundException{
   String f=u.getLastPathSegment();
   if(!f.matches("(shot|landscape|longclip|repeat)[.]mp4"))throw new java.io.FileNotFoundException();
   try{return getContext().getAssets().openFd(f);}catch(Exception e){throw new java.io.FileNotFoundException();}
 }
 public int delete(Uri u,String s,String[] a){return 0;}
 public int update(Uri u,ContentValues v,String s,String[] a){return 0;}
 public Uri insert(Uri u,ContentValues v){return null;}
}
