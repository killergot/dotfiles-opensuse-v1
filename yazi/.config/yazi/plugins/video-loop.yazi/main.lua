local M = {}

local function first_frame(path)
	local private = os.getenv("HOME") .. "/.local/lib/yazi/ffmpeg"
	local ffmpeg = fs.cha(Url(private)) and private or "ffmpeg"
	local scale = string.format("scale='min(%d,iw)':'min(%d,ih)':force_original_aspect_ratio=decrease:flags=fast_bilinear",
		math.min(rt.preview.max_width, 640), math.min(rt.preview.max_height, 640))
	return Command(ffmpeg):arg {
		"-nostdin", "-v", "error", "-threads", "2", "-i", tostring(path),
		"-map", "0:V:0", "-an", "-sn", "-dn", "-vf", scale, "-frames:v", "1",
		"-threads", "1", "-c:v", "mjpeg", "-q:v", "6", "-f", "image2pipe", "pipe:1",
	}:stdout(Command.PIPED):stderr(Command.PIPED):output()
end

function M:peek(job)
	local cache = ya.file_cache { file = job.file, skip = 0 }
	if not cache then return end
	ya.sleep(rt.preview.image_delay / 1000)

	local first = Url(tostring(cache) .. ".first.jpg")
	local stat = fs.cha(first)
	if not stat or stat.len == 0 then
		local out, err = first_frame(job.file.path)
		if not out or not out.status.success then
			return ya.preview_widget(job, Err("FFmpeg: %s", out and out.stderr or tostring(err)))
		elseif #out.stdout == 0 then
			return ya.preview_widget(job, Err("FFmpeg returned no video frame"))
		end
		local ok, write_err = fs.write(first, out.stdout)
		if not ok then return ya.preview_widget(job, write_err) end
	end
	local _, err = ya.image_show(first, job.area)
	ya.preview_widget(job, err)
end

function M:seek() end

return M
