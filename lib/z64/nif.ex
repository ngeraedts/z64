defmodule Z64.NIF do
  use Zig,
    otp_app: :z64,
    c: [
      include_dirs: ["../../c_src"],
      src: [
        "../../c_src/infback9.c",
        "../../c_src/inftree9.c"
      ],
      link_lib: {:system, "z"}
    ]

  ~Z"""
  const std = @import("std");
  const beam = @import("beam");

  const c = @cImport({
      @cInclude("stdlib.h");
      @cInclude("zlib.h");
      @cInclude("infback9.h");
  });

  export fn zcalloc(op: ?*anyopaque, items: c_uint, size: c_uint) callconv(.c) ?*anyopaque {
      _ = op;
      return c.malloc(items * size);
  }

  export fn zcfree(op: ?*anyopaque, ptr: ?*anyopaque) callconv(.c) void {
      _ = op;
      c.free(ptr);
  }

  const InputDesc = struct {
      buf: []const u8,
      pos: usize,
  };

  fn z_in(desc_ptr: ?*anyopaque, buf_ptr: [*c][*c]u8) callconv(.c) c_uint {
      const desc = @as(*InputDesc, @ptrCast(@alignCast(desc_ptr.?)));
      if (desc.pos >= desc.buf.len) {
          return 0;
      }
      buf_ptr.?.* = @constCast(desc.buf[desc.pos..].ptr);
      const remaining = desc.buf.len - desc.pos;
      desc.pos = desc.buf.len;
      return @intCast(remaining);
  }

  const OutputDesc = struct {
      allocator: std.mem.Allocator,
      buf: []u8,
      len: usize,
  };

  fn z_out(desc_ptr: ?*anyopaque, buf: [*c]u8, len: c_uint) callconv(.c) c_int {
      const desc = @as(*OutputDesc, @ptrCast(@alignCast(desc_ptr.?)));
      const needed = desc.len + len;
      if (needed > desc.buf.len) {
          var new_cap = desc.buf.len * 2;
          if (new_cap < needed) {
              new_cap = needed;
          }
          const new_buf = desc.allocator.realloc(desc.buf, new_cap) catch return 1;
          desc.buf = new_buf;
      }
      @memcpy(desc.buf[desc.len..needed], buf[0..len]);
      desc.len = needed;
      return 0;
  }

  pub fn decompress(compressed: []const u8, uncompressed_size: u32) ![]u8 {
      const window = try beam.allocator.alloc(u8, 65536);
      defer beam.allocator.free(window);

      var strm = std.mem.zeroes(c.z_stream);
      strm.zalloc = null;
      strm.zfree = null;
      strm.@"opaque" = null;

      const err_init = c.inflateBack9Init_(&strm, window.ptr, c.ZLIB_VERSION, @intCast(@sizeOf(c.z_stream)));
      if (err_init != c.Z_OK) {
          return error.InitFailed;
      }
      defer _ = c.inflateBack9End(&strm);

      var in_desc = InputDesc{
          .buf = compressed,
          .pos = 0,
      };

      const initial_cap = if (uncompressed_size > 0) uncompressed_size else 65536;
      const out_buf = try beam.allocator.alloc(u8, initial_cap);
      // We explicitly free out_desc.buf on error, so no errdefer is needed.
      // This prevents a double-free when returning error codes.

      var out_desc = OutputDesc{
          .allocator = beam.allocator,
          .buf = out_buf,
          .len = 0,
      };

      const err = c.inflateBack9(&strm, z_in, &in_desc, z_out, &out_desc);

      if (err == c.Z_STREAM_END or (err == c.Z_BUF_ERROR and in_desc.pos >= in_desc.buf.len)) {
          const final_buf = try beam.allocator.realloc(out_desc.buf, out_desc.len);
          return final_buf;
      } else {
          beam.allocator.free(out_desc.buf);
          switch (err) {
              c.Z_DATA_ERROR => return error.DataError,
              c.Z_MEM_ERROR => return error.MemError,
              c.Z_BUF_ERROR => return error.BufError,
              else => return error.UnknownError,
          }
      }
  }
  """
end
