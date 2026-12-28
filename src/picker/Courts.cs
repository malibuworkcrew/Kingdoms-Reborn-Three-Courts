using System;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Collections.Generic;

public static class Courts
{
    const int Version=253260211, Block=131072, Seats=45;
    const string Prefix="Courts ";
    static int Int(byte[] b, int p) { return BitConverter.ToInt32(b,p); }
    static long Long(byte[] b, int p) { return BitConverter.ToInt64(b,p); }
    static void Put(byte[] b, int p, byte[] value) { Buffer.BlockCopy(value,0,b,p,value.Length); }
    static void Require(bool condition,string message)
    {
        if (!condition) throw new InvalidDataException(message);
    }
    // CRC32 over the serialized byte array, excluding its own length field.
    static readonly uint[] Table=MakeTable();
    static uint[] MakeTable()
    {
        var t=new uint[256];
        for (uint i=0;i<256;i++) {
            uint x=i;
            for(int j=0;j<8;j++) x=(x>>1)^((x&1)!=0 ? 0xEDB88320u : 0u);
            t[i]=x;
        }
        return t;
    }
    static uint Crc(byte[] b)
    {
        uint x=UInt32.MaxValue;
        for(int j=4;j<b.Length;j++) x=(x>>8)^Table[(byte)(x^b[j])];
        return ~x;
    }
    static uint Adler(byte[] b,int start,int size)
    {
        uint x=1,y=0;
        int end=start+size;
        while(start<end) {
            int n=Math.Min(start+5552,end);
            while(start<n) { x+=b[start++]; y+=x; }
            x%=65521; y%=65521;
        }
        return (y<<16)|x;
    }
    static byte[] ReadChunk(byte[] file, uint crc, int size)
    {
        Require(file.Length==size && file.Length>=54,"Save file size differs from metadata.");
        int offset=0,length=0;
        while(offset<file.Length) {
            Require(file.Length-offset>=54 && Long(file,offset)==0x9E2A83C1L && Long(file,offset+8)==Block,
                "Unexpected compression format.");
            long packed=Long(file,offset+16),plain=Long(file,offset+24);
            Require(packed>6 && packed<=file.Length-offset-48 && plain>0 && plain<=Block &&
                Long(file,offset+32)==packed && Long(file,offset+40)==plain,"Invalid save block lengths.");
            offset+=48+(int)packed;
            length=checked(length+(int)plain);
        }
        Require(length>=4 && length<1073741824,"Unsupported save size.");
        byte[] raw=new byte[length];
        int pos=0;
        for(offset=0;offset<file.Length;) {
            int packed=Int(file,offset+16),plain=Int(file,offset+24);
            offset+=48;
            Require((file[offset]&15)==8 && (file[offset+1]&32)==0 &&
                ((file[offset]*256+file[offset+1])%31)==0,"Invalid zlib frame.");
            using(var s=new MemoryStream(file,offset+2,packed-6,false))
            using(var z=new DeflateStream(s,CompressionMode.Decompress)) {
                for(int done=0;done<plain;) {
                    int n=z.Read(raw,pos+done,plain-done);
                    Require(n>0,"The save has an incomplete block.");
                    done+=n;
                }
                Require(z.ReadByte()==-1,"Unexpected block data.");
            }
            offset+=packed;
            uint check=Adler(raw,pos,plain);
            for(int j=0;j<4;j++) Require(file[offset-j-1]==(byte)(check>>(j*8)),"Save block checksum failed.");
            pos+=plain;
        }
        Require(Int(raw,0)==length-4 && Crc(raw)==crc,"Save data checksum failed.");
        return raw;
    }
    static byte[] WriteChunk(byte[] raw)
    {
        using(var s=new MemoryStream())
        using(var w=new BinaryWriter(s)) {
            for(int p=0;p<raw.Length;p+=Block) {
                int n=Math.Min(Block,raw.Length-p);
                using(var compressed=new MemoryStream()) {
                    using(var z=new DeflateStream(compressed,CompressionLevel.Optimal,true)) z.Write(raw,p,n);
                    long m=compressed.Length+6;
                    w.Write(0x9E2A83C1L);w.Write((long)Block);w.Write(m);w.Write((long)n);w.Write(m);w.Write((long)n);
                    w.Write((byte)0x78);w.Write((byte)0x9C);
                    compressed.WriteTo(s);
                    uint check=Adler(raw,p,n);
                    for(int j=3;j>=0;j--) w.Write((byte)(check>>(j*8)));
                }
            }
            return s.ToArray();
        }
    }
    static bool Same(byte[] x,byte[] y)
    {
        if(x.Length!=y.Length)return false;
        for(int i=0;i<x.Length;i++)if(x[i]!=y[i])return false;
        return true;
    }
    static string FString(byte[] b,ref int p)
    {
        int n=Int(b,p);p+=4;
        Require(n>-65536 && n<65536,"Unsupported save text.");
        if(n==0)return "";
        int size=n<0 ? -2*n : n;
        string text=(n<0 ? Encoding.Unicode : Encoding.ASCII).GetString(b,p,size);
        Require(text[text.Length-1]==0,"Incomplete save text.");
        p+=size;
        return text.Substring(0,text.Length-1);
    }
    public static readonly string[] Names={"Old Duchies","Emirates","Norsemen","Shogunate","Tlatoa","Duchies","Sogdians","Karelians","Nanyue"};
    public static int BaseId(int slot) { Require(slot>=0 && slot<9,"Unknown choice."); return slot>5 ? slot-5 : slot; }
    public class Player
    {
        public int id,faction,coop,body,selection;
        public bool used;
        public string name;
        public bool compatible {get {return name.Length!=0 && coop<0 && faction>=1 && faction<=3;}}
        public bool eligible {get {return compatible && selection==faction+5 && !used;}}
        public int badge;
        public static Player Read(byte[] b,ref int p,int index)
        {
            Require((Int(b,p)==2 || Int(b,p)==0 || Int(b,p)==18) && b[p+4]==255 && (Int(b,p+5)==0 || Int(b,p+5)==1),"Unsupported player name format.");
            bool named=Int(b,p+5)==1;p+=9;
            string name=named ? FString(b,ref p) : "";
            int body=p;
            p+=48;
            FString(b,ref p);
            var x=new Player {id=index,body=body,name=name, faction=Int(b,p),coop=Int(b,p+4)};
            p+=8;
            float a=BitConverter.ToSingle(b,body+28),c=BitConverter.ToSingle(b,body+44);
            x.selection=x.faction;
            for(int i=1;i<=3;i++) {
                if(a==1f-i/4096f && (c==1f-(8+i)/8192f || c==1f-(16+i)/8192f)) {
                    x.badge=i;
                    if(x.faction==i) {
                        x.used=c==1f-(16+i)/8192f;
                        x.selection=i+5;
                    }
                }
            }
            return x;
        }
        public void Mark(byte[] b,int slot,bool redeemed)
        {
            int f=BaseId(slot);
            if(slot>=6) {
                Put(b,body+28,BitConverter.GetBytes(1f-f/4096f));
                Put(b,body+44,BitConverter.GetBytes(1f-((redeemed ? 16 : 8)+f)/8192f));
            } else if(badge!=0) {
                Put(b,body+28,BitConverter.GetBytes(1f));
                Put(b,body+44,BitConverter.GetBytes(1f));
            }
        }
    }
    static Player Profile(byte[] bytes)
    {
        Require(bytes.Length>=70 && bytes.Length<=16384 && Int(bytes,0)==Version,"Expected a 253.260211 lobby profile. Open a lobby once in this build.");
        int p=4;
        var x=Player.Read(bytes,ref p,0);
        Require(p==bytes.Length && x.name.Length>0 && (x.faction>=0 && x.faction<=5 || x.faction==11),"Unknown lobby profile format.");
        return x;
    }
    public static int Current(string file) { return Profile(File.ReadAllBytes(file)).selection; }
    public static void CheckClosed() {
        foreach(string n in new string[]{"PrototypeCity-Win64-Shipping","KingdomsReborn","PunCity"}) {
            Require(System.Diagnostics.Process.GetProcessesByName(n).Length==0,"Close Kingdoms Reborn before saving changes.");
        }
    }
    public static string SetProfile(string file, int slot)
    {
        CheckClosed();
        string dir=Path.GetDirectoryName(Path.GetFullPath(file));
        Require(Path.GetFileName(file).Equals("PlayerInfo.dat",StringComparison.OrdinalIgnoreCase) &&
            (File.GetAttributes(file)&FileAttributes.ReparsePoint)==0,"Expected a regular PlayerInfo.dat file.");
        var b=File.ReadAllBytes(file);
        Player x=Profile(b);
        Require(x.coop<0 && x.faction!=11,"Choose a separate town in the game before switching a shared lobby profile.");
        byte[] changed=(byte[])b.Clone();
        x.Mark(changed,slot,false);
        Put(changed,changed.Length-8,BitConverter.GetBytes(BaseId(slot)));
        Require(Profile(changed).selection==slot,"Could not verify the new profile.");
        if(Same(b,changed))return "Already selected.";
        string unique=Guid.NewGuid().ToString("N");
        string tmp=Path.Combine(dir,".courts-"+unique);
        string backup=Path.Combine(dir,"ThreeCourtsBackups");
        Directory.CreateDirectory(backup);
        Require((File.GetAttributes(backup)&FileAttributes.ReparsePoint)==0,"Unexpected backup location.");
        string path=Path.Combine(backup,"PlayerInfo-"+DateTime.UtcNow.ToString("yyyyMMdd-HHmmss")+"-"+unique.Substring(0,6)+".bak");
        try {
            File.WriteAllBytes(tmp,changed);
            Require(Same(b,File.ReadAllBytes(file)) && Same(changed,File.ReadAllBytes(tmp)),"The profile changed during selection. Try again.");
            CheckClosed();
            File.Replace(tmp,file,path);
            Require(Same(b,File.ReadAllBytes(path)) && Same(changed,File.ReadAllBytes(file)),"Check the profile backup in ThreeCourtsBackups.");
        } finally { if(File.Exists(tmp))File.Delete(tmp); }
        return "Previous profile saved in ThreeCourtsBackups.";
    }
    class Metadata
    {
        public byte[] b;
        public int titleStart,titleEnd;
        public string title;
        public List<Player> players=new List<Player>();
        public Metadata(byte[] bytes)
        {
            b=bytes;
            Require(Int(b,0)==Version,"Expected Kingdoms Reborn save version 253.260211.");
            int n=Int(b,4),p=8;
            Require(n>=1 && n<=30,"Unexpected number of player slots.");
            for(int i=0;i<n;i++) players.Add(Player.Read(b,ref p,i));
            titleStart=p;
            title=FString(b,ref p);
            titleEnd=p;
            Require(p+24<b.Length-48 && Int(b,b.Length-48)==4 && Int(b,b.Length-28)==4 &&
                Int(b,b.Length-8)==4 && Int(b,b.Length-4)==0x01010101,"Incomplete or unsupported save metadata.");
        }
        public uint CrcAt(int i){return BitConverter.ToUInt32(b,b.Length-44+i*4);}
        public int SizeAt(int i){return Int(b,b.Length-24+i*4);}
        public byte[] Rename(string label,uint crc,int size)
        {
            byte[] text=Encoding.ASCII.GetBytes(label+"\0");
            byte[] edited=new byte[b.Length+4+text.Length-(titleEnd-titleStart)];
            Buffer.BlockCopy(b,0,edited,0,titleStart);
            Put(edited,titleStart,BitConverter.GetBytes(text.Length));
            Put(edited,titleStart+4,text);
            int at=titleStart+4+text.Length;
            Buffer.BlockCopy(b,titleEnd,edited,at,b.Length-titleEnd);
            Put(edited,at,BitConverter.GetBytes(DateTime.Now.Ticks));
            Put(edited,edited.Length-32,BitConverter.GetBytes(crc));
            Put(edited,edited.Length-12,BitConverter.GetBytes(size));
            return edited;
        }
    }
    static Metadata ReadMeta(string dir)
    {
        return new Metadata(File.ReadAllBytes(Path.Combine(dir,"MetaData.dat")));
    }
    public static string Title(string dir) { return ReadMeta(dir).title; }
    public static Player[] Owners(string dir)
    {
        var md=ReadMeta(dir);
        if(md.title.StartsWith(Prefix,StringComparison.OrdinalIgnoreCase) ||
            md.title.StartsWith("CivPacks ",StringComparison.OrdinalIgnoreCase))return new Player[0];
        var list=new List<Player>();
        foreach(var x in md.players)if(x.compatible && !x.used)list.Add(x);
        return list.ToArray();
    }
    // A vector of plain values stores the element count and item width as int64s.
    static int Vector(byte[] b,int p,int width,int max)
    {
        long count=Long(b,p),size=Long(b,p+8);
        Require(count>=0 && count<=max && size==(count==0 ? 0 : width),"Unexpected simulation array layout.");
        return p+16+(int)(count*size);
    }
    static List<int> Series(byte[] b,int count)
    {
        var rows=new List<int>();
        for(int p=4;p<=b.Length-16;p++) {
            if(b[p]==(byte)count && b[p+1]==count/256 && Long(b,p)==count && Long(b,p+8)==4)rows.Add(p);
        }
        Require(rows.Count==Seats,"Unsupported save layout. Use a new save shortly after founding the town.");
        return rows;
    }
    class Hand
    {
        public int pos,count;
        public Dictionary<int,int> offsets=new Dictionary<int,int>();
        public Hand(byte[] raw,int row)
        {
            int p=Vector(raw,row,4,704)+4;
            for(int j=0;j<6;j++)p=Vector(raw,p,j<2 ? 1 : 2,8192);
            for(int j=0;j<2;j++) {
                long n=Long(raw,p);
                Require(n>=0 && n<512,"Invalid card inventory.");
                if(j==0){pos=p;count=(int)n;}
                p+=8;
                for(int k=0;k<n;k++,p+=42) {
                    int id=BitConverter.ToUInt16(raw,p);
                    Require(id<=703 && Int(raw,p+6)>=0 && Int(raw,p+6)<=999,"Unknown card format.");
                    if(j==0)offsets[id]=p;
                }
            }
            Require(Long(raw,p)==3 && Long(raw,p+8)==3,"Unknown card collection layout.");
        }
        public byte[] Award(byte[] raw,int[] cards,bool live)
        {
            int added=0;
            using(var extra=new MemoryStream())
            using(var w=new BinaryWriter(extra)) {
                foreach(int id in cards) {
                    int amount=GrantSize(id,live);
                    if(offsets.ContainsKey(id)) {
                        int p=offsets[id]+6;
                        Require(Int(raw,p)>0 && Int(raw,p)+amount<=9,"A reward stack is full. Use cards and save again.");
                        Put(raw,p,BitConverter.GetBytes(Int(raw,p)+amount));
                    } else {
                        added++;
                        w.Write((ushort)id);w.Write(-1);w.Write(amount);
                        for(int i=0;i<5;i++)w.Write(0);
                        w.Write(-1);w.Write(-1);w.Write(-1);
                    }
                }
                Require(count+added<=5,"Make room in the owned hand and save again. A founding pack can require three empty slots.");
                if(added==0)return raw;
                int at=pos+8+42*count;
                byte[] next=new byte[raw.Length+42*added];
                Buffer.BlockCopy(raw,0,next,0,at);
                Put(next,at,extra.ToArray());
                Buffer.BlockCopy(raw,at,next,at+42*added,raw.Length-at);
                Put(next,pos,BitConverter.GetBytes((long)(count+added)));
                Put(next,0,BitConverter.GetBytes(next.Length-4));
                return next;
            }
        }
    }
    class Simulation
    {
        public int[] money=new int[Seats];
        public Hand[] hands=new Hand[Seats];
        public Simulation(byte[] b,Metadata md)
        {
            var managers=Series(b,513);
            var cards=Series(b,704);
            foreach(int m in managers) {
                Require(Long(b,m+2076)==21 && Long(b,m+2084)==4,"Unexpected player manager structure.");
            }
            foreach(Player x in md.players)if(x.eligible) {
                int p=managers[x.id]-967;
                Require(Int(b,p)==0 && Int(b,p+32)>=0,"Found the town first, then create a new manual save.");
                Require(Long(b,p+56)==1 && Long(b,p+64)==4 && Int(b,p+72)==x.id && b[p+76]==x.faction,
                    "The founding settlement could not be matched to the player. Use a save before founding additional towns.");
            }
            int p0=managers[Seats-1]+2192;
            Require(Long(b,p0-16)==0 && Long(b,p0-8)==0,"Unsupported player data.");
            for(int i=0;i<Seats;i++) {
                money[i]=p0;
                long balance=Long(b,p0);
                Require(balance>-1000000000000L && balance<1000000000000L && Int(b,p0+12)>=0 && Int(b,p0+12)<10000,
                    "Invalid treasury data.");
                p0=Vector(b,p0+16,4,256);
                hands[i]=new Hand(b,cards[i]);
            }
            Require(p0<cards[0],"Invalid save record ordering.");
        }
    }

    static int GrantSize(int id,bool live) { return id==622 ? (live ? 3 : 2) : id==640 && live ? 2 : 1; }
    static int[] Grants(int faction)
    {
        if(faction==1)return new int[]{45}; // TradingPost
        if(faction==2)return new int[]{15,640,623}; // Forester, CrateWood, WildCardIndustry
        return new int[]{622,536}; // WildCardFood, SustainabilityBook
    }
    static byte[] Award(byte[] raw,Metadata md,bool live)
    {
        var before=new Simulation(raw,md);
        byte[] edited=(byte[])raw.Clone();
        int matches=0;
        // Descending order keeps earlier hand and treasury offsets stable.
        for(int i=md.players.Count-1;i>=0;i--) {
            Player x=md.players[i];
            if(!x.eligible)continue;
            matches++;
            if(x.faction==1)Put(edited,before.money[i],BitConverter.GetBytes(Long(raw,before.money[i])+(live ? 45500L : 35000L)));
            edited=before.hands[i].Award(edited,Grants(x.faction),live);
        }
        Require(matches>0,"This save has no matching human town. Choose Emirates, Norsemen or Shogunate.");
        var after=new Simulation(edited,md);
        for(int i=0;i<Seats;i++) {
            int faction=i<md.players.Count && md.players[i].eligible ? md.players[i].faction : 0;
            Require(Long(edited,after.money[i])==Long(raw,before.money[i])+(faction==1 ? (live ? 45500L : 35000L) : 0),"Balance verification failed.");
            if(faction!=0)foreach(int id in Grants(faction)) {
                int old=before.hands[i].offsets.ContainsKey(id) ? Int(raw,before.hands[i].offsets[id]+6) : 0;
                Require(Int(edited,after.hands[i].offsets[id]+6)==old+GrantSize(id,live),"Card verification failed.");
            }
        }
        return edited;
    }
    static string FileName(int i) {return "GameData"+i+".dat";}
    public static string Run(string source,string destination,bool inspect,bool live,int[] seatIds,byte[] expectedMeta)
    {
        string src=Path.GetFullPath(source).TrimEnd(Path.DirectorySeparatorChar);
        var md=ReadMeta(src);
        if(!inspect)CheckClosed();
        Require(expectedMeta!=null && Same(md.b,expectedMeta),"The selected save has changed. Refresh and check the roster.");
        Require(!md.title.StartsWith(Prefix,StringComparison.OrdinalIgnoreCase) &&
            !md.title.StartsWith("CivPacks ",StringComparison.OrdinalIgnoreCase),"This copy already has founding grants.");
        var selected=new HashSet<int>(seatIds);
        Require(selected.Count>0 && selected.Count==seatIds.Length,"Select a court for at least one town.");
        var list=new List<string>();
        foreach(var x in md.players) {
            x.selection=x.faction;
            if(selected.Remove(x.id)) {
                Require(x.compatible && !x.used,"A selected seat cannot receive a court bonus.");
                x.selection=x.faction+5;
                list.Add(x.name+" / "+Names[x.selection]);
            }
        }
        Require(selected.Count==0,"The roster has changed. Refresh and try again.");
        string summary=String.Join(", ",list.ToArray());
        string stamp=DateTime.Now.ToString("yyyyMMdd HHmmss");
        string label=Prefix+(live ? "Wild " : "")+stamp;
        string dst=Path.GetFullPath(String.IsNullOrEmpty(destination) ?
            Path.Combine(Path.GetDirectoryName(src),label.Replace(' ','_')+"_253") : destination).TrimEnd(Path.DirectorySeparatorChar);
        Require(!String.Equals(src,dst,StringComparison.OrdinalIgnoreCase) &&
            !dst.StartsWith(src+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase),"Choose a separate destination.");
        string parent=Path.GetDirectoryName(dst);
        Require(Directory.Exists(parent),"The destination parent folder does not exist.");
        Require(inspect || (!Directory.Exists(dst) && !File.Exists(dst)),"The destination already exists. No files were changed.");
        var files=new byte[4][];
        byte[] raw=null;
        for(int i=0;i<4;i++) {
            files[i]=File.ReadAllBytes(Path.Combine(src,FileName(i)));
            raw=ReadChunk(files[i],md.CrcAt(i),md.SizeAt(i));
        }
        byte[] result=Award(raw,md,live);
        files[3]=WriteChunk(result);
        var changed=new Metadata(md.Rename(label,Crc(result),files[3].Length));
        foreach(var x in md.players)if(x.compatible && !x.used)x.Mark(changed.b,x.selection,x.eligible);
        var checkedMd=new Metadata(changed.b);
        foreach(var x in md.players)if(x.compatible && !x.used)
            Require(checkedMd.players[x.id].used==x.eligible && checkedMd.players[x.id].selection==x.selection,"Court badge verification failed.");
        Require(changed.title==label && Same(result,ReadChunk(files[3],changed.CrcAt(3),changed.SizeAt(3))),
            "Generated save did not pass verification.");
        Require(Same(md.b,ReadMeta(src).b),"The source changed during the operation. Save again and retry.");
        if(inspect)return "Verified in memory. No files created.\n"+summary;
        string temp=Path.Combine(parent,".founding-"+Guid.NewGuid().ToString("N"));
        CheckClosed();
        Directory.CreateDirectory(temp);
        try {
            for(int i=0;i<4;i++) {
                string path=Path.Combine(temp,FileName(i));
                File.WriteAllBytes(path,files[i]);
                Require(Same(files[i],File.ReadAllBytes(path)),"Output verification failed.");
            }
            File.WriteAllBytes(Path.Combine(temp,"MetaData.dat"),changed.b);
            Require(Same(changed.b,ReadMeta(temp).b),"Output metadata verification failed.");
            Directory.Move(temp,dst);
        } finally {
            if(Directory.Exists(temp)) {
                for(int i=0;i<4;i++)File.Delete(Path.Combine(temp,FileName(i)));
                File.Delete(Path.Combine(temp,"MetaData.dat"));
                Directory.Delete(temp);
            }
        }
        return "Created and verified "+label+"\n"+summary+"\n"+dst;
    }
}
