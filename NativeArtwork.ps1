Add-Type -AssemblyName System.Drawing

if (!("NordNativeArtwork.TgaWriter" -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.IO;
using System.Text;
using System.Drawing;
using System.Drawing.Imaging;

namespace NordNativeArtwork
{
    public static class TgaWriter
    {
        public static void Convert(
            string input,
            string output,
            int width,
            int height,
            int depth)
        {
            if (depth != 24 && depth != 32)
                throw new ArgumentException("Invalid TGA depth");

            using (Bitmap source = new Bitmap(input))
            using (Bitmap image = new Bitmap(
                source, width, height))
            using (BinaryWriter writer = new BinaryWriter(
                File.Create(output)))
            {
                byte[] header = new byte[18];

                header[2] = 2;
                header[12] = (byte)(width & 255);
                header[13] = (byte)(width >> 8);
                header[14] = (byte)(height & 255);
                header[15] = (byte)(height >> 8);
                header[16] = (byte)depth;
                header[17] = (byte)(depth == 32 ? 8 : 0);

                writer.Write(header);

                byte[] row = new byte[width * (depth / 8)];

                for (int y = height - 1; y >= 0; y--)
                {
                    int offset = 0;

                    for (int x = 0; x < width; x++)
                    {
                        Color pixel = image.GetPixel(x, y);

                        row[offset++] = pixel.B;
                        row[offset++] = pixel.G;
                        row[offset++] = pixel.R;

                        if (depth == 32)
                            row[offset++] = pixel.A;
                    }

                    writer.Write(row);
                }

                writer.Write((uint)0);
                writer.Write((uint)0);
                writer.Write(
                    Encoding.ASCII.GetBytes("TRUEVISION-XFILE."));
                writer.Write((byte)0);
            }
        }
    }
}
"@
}

function Set-NativeArtwork {
    param(
        [string]$MetaDirectory,
        [string]$Icon,
        [string]$TV,
        [string]$DRC
    )

    $Assets = @(
        @{
            Source = $Icon
            Name = "iconTex.tga"
            Width = 128
            Height = 128
            Depth = 32
        },
        @{
            Source = $TV
            Name = "bootTvTex.tga"
            Width = 1280
            Height = 720
            Depth = 24
        },
        @{
            Source = $DRC
            Name = "bootDrcTex.tga"
            Width = 854
            Height = 480
            Depth = 24
        }
    )

    foreach ($Asset in $Assets) {
        if (!(Test-Path -LiteralPath $Asset.Source)) {
            throw "Artwork source missing: $($Asset.Source)"
        }

        $Destination = Join-Path $MetaDirectory $Asset.Name

        [NordNativeArtwork.TgaWriter]::Convert(
            $Asset.Source,
            $Destination,
            $Asset.Width,
            $Asset.Height,
            $Asset.Depth
        )

        $Bytes = [IO.File]::ReadAllBytes($Destination)

        $ExpectedLength = 18 +
            ($Asset.Width * $Asset.Height * ($Asset.Depth / 8)) +
            26

        if ($Bytes.Length -ne $ExpectedLength) {
            throw "Incorrect TGA length: $($Asset.Name)"
        }

        if ([BitConverter]::ToUInt32($Bytes,0) -ne 0x00020000) {
            throw "Invalid TGA header: $($Asset.Name)"
        }

        if (
            [BitConverter]::ToUInt16($Bytes,12) -ne $Asset.Width -or
            [BitConverter]::ToUInt16($Bytes,14) -ne $Asset.Height -or
            $Bytes[16] -ne $Asset.Depth
        ) {
            throw "Invalid TGA dimensions: $($Asset.Name)"
        }

        $Signature = [Text.Encoding]::ASCII.GetString(
            $Bytes,($Bytes.Length - 18),17
        )

        if ($Signature -ne "TRUEVISION-XFILE.") {
            throw "Invalid TGA footer: $($Asset.Name)"
        }

        Write-Host "PASS: $($Asset.Name) - $($Asset.Width)x$($Asset.Height), $($Asset.Depth)-bit"
    }
}
