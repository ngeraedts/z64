defmodule Z64Test do
  use ExUnit.Case
  doctest Z64

  test "decompress/2 with raw deflate payloads (subset of deflate64)" do
    original = "Hello, this is a beautiful test string to verify our Deflate64 NIF decompressor!"
    compressed = compress_raw(original)

    # Decompress using NIF
    assert decompressed = Z64.NIF.decompress(compressed, byte_size(original))
    assert decompressed == original
  end

  test "large payload ZIP extraction" do
    original = String.duplicate("Deflate64 and Zigler are amazing! ", 1000)
    zip_data = build_mock_zip("large.txt", original)

    assert {:ok, extracted} = Z64.extract_entry(zip_data, "large.txt")
    assert extracted == original
  end

  test "invalid payload decompress/2 returns data error" do
    assert_raise ErlangError, fn ->
      Z64.NIF.decompress(<<"invalid data here">>, 100)
    end
  end

  test "ZIP parsing: list_entries/1, extract_entry/2 and unzip/2 with mock ZIP" do
    filename = "test_file.txt"
    file_content = "This is the content of the file zipped in the archive."
    zip_data = build_mock_zip(filename, file_content)

    # 1. Test listing entries
    assert {:ok, entries} = Z64.list_entries(zip_data)
    assert length(entries) == 1
    [entry] = entries
    assert entry.filename == filename
    assert entry.uncompressed_size == byte_size(file_content)
    assert entry.compression_method == 8

    # 2. Test extracting entry
    assert {:ok, extracted} = Z64.extract_entry(zip_data, filename)
    assert extracted == file_content

    # 3. Test non-existent file
    assert {:error, :file_not_found} = Z64.extract_entry(zip_data, "non_existent.txt")

    # 4. Test unzip/2 to temp directory
    temp_dir =
      Path.join(System.tmp_dir!(), "z64_test_unzip_#{System.unique_integer([:positive])}")

    on_exit(fn -> File.rm_rf!(temp_dir) end)

    assert :ok = Z64.unzip(zip_data, temp_dir)
    target_file = Path.join(temp_dir, filename)
    assert File.exists?(target_file)
    assert File.read!(target_file) == file_content
  end

  # Helper to compress raw deflate (no zlib headers)
  defp compress_raw(data) do
    z = :zlib.open()

    try do
      # -15 specifies raw deflate stream without headers (like in ZIP files)
      :zlib.deflateInit(z, :default, :deflated, -15, 8, :default)
      compressed = :zlib.deflate(z, data, :finish)
      :zlib.deflateEnd(z)
      IO.iodata_to_binary(compressed)
    after
      :zlib.close(z)
    end
  end

  # Helper to construct a valid in-memory ZIP archive
  defp build_mock_zip(filename, data) do
    compressed = compress_raw(data)
    comp_size = byte_size(compressed)
    uncomp_size = byte_size(data)
    crc = :erlang.crc32(data)

    # Local File Header (offset 0)
    local_header = <<
      # signature
      0x50,
      0x4B,
      0x03,
      0x04,
      # version needed to extract
      20::little-16,
      # flags
      0::little-16,
      # method (deflate)
      8::little-16,
      # mod time
      0::little-16,
      # mod date
      0::little-16,
      crc::little-32,
      comp_size::little-32,
      uncomp_size::little-32,
      byte_size(filename)::little-16,
      # extra length
      0::little-16,
      filename::binary,
      compressed::binary
    >>

    # Central Directory Record
    cd_offset = byte_size(local_header)

    cd_entry = <<
      # signature
      0x50,
      0x4B,
      0x01,
      0x02,
      # version made by
      20::little-16,
      # version needed to extract
      20::little-16,
      # flags
      0::little-16,
      # method
      8::little-16,
      # mod time
      0::little-16,
      # mod date
      0::little-16,
      crc::little-32,
      comp_size::little-32,
      uncomp_size::little-32,
      byte_size(filename)::little-16,
      # extra length
      0::little-16,
      # comment length
      0::little-16,
      # disk start
      0::little-16,
      # internal attr
      0::little-16,
      # external attr
      0::little-32,
      # local header offset
      0::little-32,
      filename::binary
    >>

    cd_size = byte_size(cd_entry)

    # End of Central Directory Record (EOCD)
    eocd = <<
      # signature
      0x50,
      0x4B,
      0x05,
      0x06,
      # disk number
      0::little-16,
      # disk start of central directory
      0::little-16,
      # entries on this disk
      1::little-16,
      # total entries in central directory
      1::little-16,
      cd_size::little-32,
      cd_offset::little-32,
      # comment length
      0::little-16
    >>

    local_header <> cd_entry <> eocd
  end
end
