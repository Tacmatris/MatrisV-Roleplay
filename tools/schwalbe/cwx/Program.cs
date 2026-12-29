using System;using System.IO;using System.Xml;using CodeWalker.GameFiles;
static class P{
 static int Main(string[] a){
  foreach (var l in File.ReadAllLines(Path.Combine(AppContext.BaseDirectory,"strings.txt"))) { JenkIndex.Ensure(l); JenkIndex.Ensure(l.ToLowerInvariant()); }
  for(int i=1;i+1<a.Length;i+=2){ string inp=a[i],outp=a[i+1];
   if(a[0]=="bin2xml"){ var d=File.ReadAllBytes(inp);var dir=outp+"_tex";Directory.CreateDirectory(dir);
     var e=RpfFile.CreateResourceFileEntry(ref d,0); e.Name=Path.GetFileName(inp); e.NameLower=e.Name.ToLowerInvariant(); d=ResourceBuilder.Decompress(d);
     string x; if(inp.EndsWith(".yft")){var y=new YftFile();y.Load(d,e);x=YftXml.GetXml(y,dir);} else if(inp.EndsWith(".ydr")){var y=new YdrFile();y.Load(d,e);x=YdrXml.GetXml(y,dir);} else if(inp.EndsWith(".ytyp")){var y=new YtypFile();y.Load(d,e);x=MetaXml.GetXml(y.Meta);} else {var y=new YtdFile();y.Load(d,e);x=YtdXml.GetXml(y,dir);}
     File.WriteAllText(outp,x);
   } else { var doc=new XmlDocument();doc.Load(inp);var dir=Path.Combine(Path.GetDirectoryName(Path.GetFullPath(inp)),Path.GetFileName(inp).Replace(".yft.xml","").Replace(".ytd.xml",""));
     byte[] o; if(inp.EndsWith(".ydr.xml")) o=XmlYdr.GetYdr(doc,Path.GetDirectoryName(Path.GetFullPath(inp))).Save(); else if(inp.EndsWith(".ytyp.xml")) o=XmlMeta.GetData(doc,MetaFormat.RSC,""); else if(inp.EndsWith(".yft.xml")) o=XmlYft.GetYft(doc,dir).Save(); else o=XmlYtd.GetYtd(doc,dir).Save();
     File.WriteAllBytes(outp,o);
   } Console.WriteLine($"{inp} -> {outp} {new FileInfo(outp).Length}"); }
  return 0;}}
