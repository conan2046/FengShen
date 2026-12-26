// 从道具美术表导出的 packing.tsv 和封神原画重建 packed.png。
// 在 Outputs/GeneratedImages/道具图标_装备风格_v1 运行 ItemPack.exe pack。
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;

class ItemPack {
 class Part {
  public Rectangle box;
  public int label,area;
  public int X {get{return box.Left+box.Width/2;}}
  public int Y {get{return box.Top+box.Height/2;}}
 }
 static List<Bitmap> Load(string path,int cols) {
  using(var src=new Bitmap(path)){
   int w=src.Width,h=src.Height, ncols=cols;
   int[] a=new int[w*h],seg=new int[w*h],buf=new int[w*h];
   var d=src.LockBits(new Rectangle(0,0,w,h),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
   Marshal.Copy(d.Scan0,a,0,a.Length);src.UnlockBits(d);
   int label=0;
   var all=new List<Part>();
   var dirs=new[]{-1,1,-w,w};
   for(int i=0;i<a.Length;i++){
    if(seg[i]!=0||((uint)a[i]>>24)<105)continue;
    buf[0]=i;int size=1,x0=w,y0=h,x1=0,y1=0;seg[i]=++label;
    for(int j=0;j<size;j++){
     int p=buf[j],x=p%w,y=p/w;
     x0=Math.Min(x0,x);x1=Math.Max(x1,x);y0=Math.Min(y0,y);y1=Math.Max(y1,y);
     foreach(int step in dirs){
      int k=p+step;
      if(k<0||k>=a.Length||Math.Abs(x-k%w)>1||seg[k]!=0||((uint)a[k]>>24)<105)continue;
      seg[k]=label;buf[size++]=k;
     }
    }
    if(size>=40)all.Add(new Part{label=label,box=Rectangle.FromLTRB(x0,y0,x1+1,y1+1),area=size});
   }
   Console.WriteLine("{0} {1} components in {2}x{3}",Path.GetFileName(path),all.Count,w,h);
   var output=new List<Bitmap>();
   for(int row=0;row<cols;row++){
    for(int col=0;col<ncols;col++){
     double tx=(col+.5)*w/cols,ty=(row+.5)*h/cols;
     var parts=all.Where(p=>Math.Abs(tx-p.X)<w*.5/cols && Math.Abs(ty-p.Y)<h*.5/cols).OrderByDescending(p=>p.area).ToList();
     if(parts.Count==0 || parts[0].area<1000){
      Console.WriteLine("missing cell {0} at x{1:F0} y{2:F0}",row*cols+col+1,tx,ty);output.Add(null);continue;
     }
     var main=parts[0];
     var box=main.box;
     foreach(var p in parts.Skip(1))box=Rectangle.Union(box,p.box);
     if(box.Width>1.15*w/cols||box.Height>1.16*h/cols||box.Left==0||box.Top==0||box.Right==w||box.Bottom==h||parts.Count>1)
      Console.WriteLine("inspect {0} {1} {2}",row*cols+col+1,box,parts.Count);
     var bmp=new Bitmap(box.Width+4,box.Height+4,PixelFormat.Format32bppArgb);
     var ids=new HashSet<int>(parts.Select(p=>p.label));
     for(int y=Math.Max(0,box.Top-1);y<Math.Min(h,box.Bottom+1);y++)for(int x=Math.Max(0,box.Left-1);x<Math.Min(w,box.Right+1);x++){
      int p=x+y*w;
      if(!ids.Contains(seg[p]) && !(seg[p]==0 && dirs.Any(s=>p+s>=0&&p+s<a.Length&&ids.Contains(seg[p+s]))))continue;
      bmp.SetPixel(x-box.X+2,y-box.Y+2,Color.FromArgb(a[p]));
     }
     output.Add(bmp);
    }
   }
   return output;
  }
 }
 public static void Main(string[] args){
  var parts=new List<List<Bitmap>>();
  parts.Add(Load("source.png",4));
  for(int i=1;i<=8;i++){
   if(!File.Exists("batch"+i+".png"))break;
   parts.Add(Load("batch"+i+".png",8));
  }
  if(args.Length==0)return;
  var dims=File.ReadAllLines("packing.tsv");
  var wh=dims[0].Split('\t').Select(int.Parse).ToArray();
  using(var sheet=new Bitmap(wh[0],wh[1],PixelFormat.Format32bppArgb)){
   using(var g=Graphics.FromImage(sheet)){
    g.InterpolationMode=InterpolationMode.HighQualityBicubic;
    g.PixelOffsetMode=PixelOffsetMode.HighQuality;
    foreach(string row in dims.Skip(1)){
     var v=row.Split('\t').Select(int.Parse).ToArray();
     int x=v[0],y=v[1],w=v[2],h=v[3];
     var piece=parts[v[4]][v[5]-1];
     if(piece==null)throw new Exception(row);
     double ratio=Math.Min(w*.84/piece.Width,h*.84/piece.Height);
     int pw=(int)Math.Round(piece.Width*ratio),ph=(int)Math.Round(piece.Height*ratio);
     g.DrawImage(piece,new Rectangle(x+(w-pw)/2,y+(h-ph)/2,pw,ph));
    }
   }
   var occupied=new bool[sheet.Width*sheet.Height];
   var hashes=new HashSet<string>();
   foreach(var row in dims.Skip(1)){
    var v=row.Split('\t').Select(int.Parse).ToArray();int w=v[2],h=v[3],area=0;
    using(var bytes=new MemoryStream()){
     for(int j=-2;j<h+2;j++) for(int i=-2;i<w+2;i++){
       int x=v[0]+i,y=v[1]+j,idx=y*sheet.Width+x;
       if(x<0||x>=sheet.Width||y<0||y>=sheet.Height||occupied[idx])throw new Exception("overlap "+row);
       occupied[idx]=true;
       var rgba=sheet.GetPixel(x,y);
       if(rgba.A>0&&(i<2||j<2||i>=w-2||j>=h-2))throw new Exception("gutter "+row);
       if(rgba.A>100)area++;
       bytes.WriteByte(rgba.A);bytes.WriteByte(rgba.R);bytes.WriteByte(rgba.G);bytes.WriteByte(rgba.B);
     }
     if(area<0.04*w*h)throw new Exception("empty "+row);
     using(var hash=System.Security.Cryptography.SHA256.Create())
       if(!hashes.Add(Convert.ToBase64String(hash.ComputeHash(bytes.ToArray()))))throw new Exception("duplicate "+row);
    }
   }
   Console.WriteLine("Verified "+hashes.Count+" frames in "+sheet.Width+"x"+sheet.Height);
   sheet.Save("packed.png",ImageFormat.Png);
  }
 }
}
