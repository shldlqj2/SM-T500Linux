// SM-T500 (Snapdragon 662 / Adreno 610 / 3GB RAM) Firefox ESR tuning
// Avoid CPU-heavy AV1 and VP9 software decoding on YouTube; prefer H.264 (avc1)
pref("media.av1.enabled", false);
pref("media.mediasource.vp9.enabled", false);

// Ensure Adreno 610 GPU WebRender & 2D canvas acceleration and smooth touch scrolling
pref("gfx.webrender.all", true);
pref("gfx.canvas.accelerated", true);
pref("layers.acceleration.force-enabled", true);
pref("apz.overscroll.enabled", true);
pref("apz.gtk.kinetic_scroll.enabled", true);
pref("general.smoothScroll", true);
pref("dom.w3c_touch_events.enabled", 1);

// Keep memory footprint lean and disable heavy accessibility tree on 2.68 GiB RAM
pref("dom.ipc.processCount", 2);
pref("browser.tabs.unloadOnLowMemory", true);
pref("browser.sessionhistory.max_total_viewers", 2);
pref("accessibility.force_disabled", 1);

// Faster rendering & network responsiveness
pref("nglayout.initialpaint.delay", 0);
pref("nglayout.initialpaint.delay_in_oopif", 0);
pref("content.notify.interval", 100000);
pref("network.http.max-persistent-connections-per-server", 8);
pref("network.dnsCacheEntries", 2000);
pref("network.dnsCacheExpiration", 3600);

// Protect eMMC: cap the disk cache, keep a bounded RAM cache, write session state less often
pref("browser.cache.disk.smart_size.enabled", false);
pref("browser.cache.disk.capacity", 262144);        // 256 MiB (KiB units)
pref("browser.cache.memory.capacity", 65536);       // 64 MiB (KiB units)
pref("browser.cache.memory.max_entry_size", 16384); // 16 MiB max RAM cache entry
pref("browser.sessionstore.interval", 60000);       // 15 s -> 60 s
pref("media.memory_cache_max_size", 65536);         // 64 MiB media buffer in RAM
pref("media.cache_readahead_limit", 30);
pref("media.cache_resume_threshold", 15);

// Reduce idle background CPU/RAM/network from telemetry and Pocket
pref("toolkit.telemetry.enabled", false);
pref("datareporting.healthreport.uploadEnabled", false);
pref("browser.newtabpage.activity-stream.feeds.telemetry", false);
pref("browser.ping-centre.telemetry", false);
pref("extensions.pocket.enabled", false);
