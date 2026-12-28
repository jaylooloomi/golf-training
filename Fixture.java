package qa.field;
import android.app.*;
import android.os.*;
import android.content.*;
import android.net.Uri;
import java.io.*;
public class Fixture extends Activity {
 public void onCreate(Bundle b){
  super.onCreate(b);
  try{
    String name=new BufferedReader(new InputStreamReader(openFileInput("name"))).readLine();
    Intent result=new Intent();
    Uri target=getIntent().getParcelableExtra("output");
    if(target!=null) {
      try(InputStream in=getAssets().open(name+".mp4"); OutputStream out=getContentResolver().openOutputStream(target)){
        byte[] block=new byte[65536]; int n;
        while((n=in.read(block))>0)out.write(block,0,n);
      }
    } else {
      target=Uri.parse("android.resource://qa.field/raw/"+name);
    }
    result.setDataAndType(target,"video/mp4");
    result.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
    setResult(RESULT_OK,result);
  }catch(Exception e){android.util.Log.e("FieldQA","Error",e);}
  finish();
 }
}
