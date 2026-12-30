package orbit;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;

/** Packaging only. A build without a pin never consults the network for releases. */
public final class UpdateStamp {
    public static void main(String[] args)throws Exception{
        Path output=Path.of(args[0]).resolve(ReleaseInfo.STAMP);
        String pin=System.getenv("ORBIT_UPDATE_PUBLIC_KEY");
        if(pin==null||pin.isEmpty()){
            if(Files.exists(output))throw new IOException("Unexpected release metadata");
            return;
        }
        ReleaseInfo.Stamp stamp=ReleaseInfo.Stamp.make(System.getenv("ORBIT_BUILD_NUMBER"),args[1],pin);
        Files.createDirectories(output.getParent());
        Files.writeString(output,"product="+ReleaseInfo.PRODUCT+"\nbuild="+stamp.build()+"\nversion="+stamp.version()+
            "\npin="+stamp.pin()+"\n", StandardCharsets.US_ASCII,StandardOpenOption.CREATE_NEW);
    }
}
