defmodule Z64.Entry do
  @moduledoc """
  Represents a file entry within a ZIP archive.
  """

  @enforce_keys [
    :filename,
    :version_made,
    :version_needed,
    :flags,
    :compression_method,
    :last_mod_time,
    :last_mod_date,
    :crc32,
    :compressed_size,
    :uncompressed_size,
    :local_header_offset
  ]

  defstruct [
    :filename,
    :version_made,
    :version_needed,
    :flags,
    :compression_method,
    :last_mod_time,
    :last_mod_date,
    :crc32,
    :compressed_size,
    :uncompressed_size,
    :local_header_offset
  ]

  @type t :: %__MODULE__{
          filename: String.t() | binary(),
          version_made: non_neg_integer(),
          version_needed: non_neg_integer(),
          flags: non_neg_integer(),
          compression_method: non_neg_integer(),
          last_mod_time: non_neg_integer(),
          last_mod_date: non_neg_integer(),
          crc32: non_neg_integer(),
          compressed_size: non_neg_integer(),
          uncompressed_size: non_neg_integer(),
          local_header_offset: non_neg_integer()
        }
end
