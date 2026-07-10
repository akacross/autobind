local DownloadManager = {}
DownloadManager._VERSION = '1.0.3a'
DownloadManager.__index = DownloadManager

-- Default configuration
local defaultConfig = {
    maxConcurrentDownloads = 10,
    timeout = 30, -- seconds
    userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36',
    maxRetries = 3,
    retryDelay = 1, -- seconds
    maxRedirects = 5,
    verifySSL = true,
    tempDir = getWorkingDirectory() .. '\\temp\\'
}

-- Required libraries
local lanes = require('lanes')
lanes.configure()

-- Utility functions
local function shallowCopy(orig)
    local orig_type = type(orig)
    local copy
    if orig_type == 'table' then
        copy = {}
        for orig_key, orig_value in pairs(orig) do
            copy[orig_key] = orig_value
        end
    else
        copy = orig
    end
    return copy
end

local function mergeTables(t1, t2)
    local result = shallowCopy(t1)
    for k, v in pairs(t2 or {}) do
        result[k] = v
    end
    return result
end

if not _G['lanes.download_manager'] then
    local linda = lanes.linda()

    local download_lane_gen = lanes.gen('*', {
        package = {
            path = package.path,
            cpath = package.cpath,
        },
    },
    function(linda, taskType, fileUrl, filePath, identifier, tempFilePath)
        local ltn12 = require('ltn12')       -- For HTTP progress sink
        local http = require('socket.http')  -- For HTTP requests
        local https = require('ssl.https')   -- For HTTPS requests
        local lfs = require('lfs')           -- LuaFileSystem
        local url = require('socket.url')    -- URL parsing

        if taskType == "download" then
            local writePath = tempFilePath or filePath
            -- Ensure the output directory exists
            local dir = filePath:match("^(.*[/\\])")
            if dir and dir ~= "" then
                local attrs = lfs.attributes(dir)
                if not attrs then
                    local path = ""
                    for folder in string.gmatch(dir, "[^/\\]+[/\\]?") do
                        path = path .. folder
                        local attr = lfs.attributes(path)
                        if not attr then
                            local success, err = lfs.mkdir(path)
                            if not success then
                                linda:send('error_' .. identifier, { error = "Directory Creation Error: " .. tostring(err) })
                                return
                            end
                        end
                    end
                end
            end

            local wdir = writePath:match("^(.*[/\\])")
            if wdir and wdir ~= "" then
                local attrs = lfs.attributes(wdir)
                if not attrs then
                    local path = ""
                    for folder in string.gmatch(wdir, "[^/\\]+[/\\]?") do
                        path = path .. folder
                        local attr = lfs.attributes(path)
                        if not attr then
                            local success, err = lfs.mkdir(path)
                            if not success then
                                linda:send('error_' .. identifier, { error = "Directory Creation Error: " .. tostring(err) })
                                return
                            end
                        end
                    end
                end
            end

            -- Prepare variables for progress tracking
            local progressData = {
                downloaded = 0,
                total = 0,
            }

            -- Create a sink that writes to the file and updates progress
            local outputFile, err = io.open(writePath, "wb")
            if not outputFile then
                linda:send('error_' .. identifier, { error = "File Open Error: " .. tostring(err) })
                return
            end

            -- Determine whether to use HTTP or HTTPS
            local parsed_url = url.parse(fileUrl)
            local http_request = http.request
            if parsed_url and parsed_url.scheme == "https" then
                http_request = https.request
            end

            -- Perform a HEAD request to get the total size
            local _, code, headers = http_request{
                url = fileUrl,
                method = "HEAD",
            }

            if code == 200 and headers then
                local contentLength = headers["content-length"] or headers["Content-Length"]
                if contentLength then
                    progressData.total = tonumber(contentLength)
                else
                    linda:send('error_' .. identifier, { error = "Content-Length header not found for URL: " .. fileUrl })
                end
            else
                linda:send('error_' .. identifier, { error = "HEAD request failed with code: " .. code .. " for URL: " .. fileUrl })
            end

            -- Create a custom sink function
            local stopDownload = false  -- Control variable
            local function progressSink(chunk, sinkErr)
                if stopDownload then
                    -- Do nothing if download should stop
                    return nil  -- Return nil to stop the sink
                end

                if chunk then
                    -- Write the chunk to the file
                    local success, writeErr = outputFile:write(chunk)
                    if not success then
                        linda:send('error_' .. identifier, { error = "File Write Error: " .. tostring(writeErr) })
                        stopDownload = true  -- Signal to stop further processing
                        -- Close the file to release resources
                        outputFile:close()
                        return nil  -- Return nil to stop the sink
                    else
                        -- Update progress
                        progressData.downloaded = progressData.downloaded + #chunk
                        linda:send('progress_' .. identifier, {
                            downloaded = progressData.downloaded,
                            total = progressData.total,
                        })
                    end
                    return 1  -- Continue processing
                else
                    -- No more data; close the file
                    outputFile:close()
                    
                    -- For files with known size, ensure we report the full download
                    if progressData.total > 0 and progressData.downloaded < progressData.total then
                        progressData.downloaded = progressData.total
                    end
                    
                    return nil  -- End the sink
                end
            end

            -- Use the custom sink in the HTTP request
            local requestSuccess, requestCode, requestHeaders, requestStatus = http_request{
                url = fileUrl,
                method = "GET",
                sink = progressSink,
                headers = {
                    ["Accept-Encoding"] = "identity",  -- Disable compression
                },
                redirect = false,
            }

            -- Handle unsuccessful requests
            if not requestSuccess or not (requestCode == 200 or requestCode == 206) then
                os.remove(writePath)
                local errorMsg = "HTTP Error: " .. tostring(requestCode)
                linda:send('error_' .. identifier, { error = errorMsg })
            else
                if writePath ~= filePath then
                    local attr = lfs.attributes(filePath)
                    if attr then
                        os.remove(filePath)
                    end
                    local ok, err = os.rename(writePath, filePath)
                    if not ok then
                        local src = io.open(writePath, "rb")
                        if src then
                            local dst = io.open(filePath, "wb")
                            if dst then
                                while true do
                                    local data = src:read(65536)
                                    if not data then break end
                                    local w = dst:write(data)
                                    if not w then break end
                                end
                                dst:close()
                            end
                            src:close()
                            os.remove(writePath)
                        end
                    end
                end
                linda:send('completed_' .. identifier, {
                    downloaded = progressData.downloaded,
                    total = progressData.total,
                })
            end

        elseif taskType == "fetch" then
            -- Determine whether to use HTTP or HTTPS
            local parsed_url = url.parse(fileUrl)
            local http_request = http.request
            if parsed_url and parsed_url.scheme == "https" then
                http_request = https.request
            end

            -- Perform the request
            local response_body = {}
            local res, code, response_headers, status = http_request{
                url = fileUrl,
                sink = ltn12.sink.table(response_body),
                headers = {
                    ["Accept-Encoding"] = "identity",  -- Disable compression
                }
            }

            if code == 200 then
                local content = table.concat(response_body)
                linda:send('completed_' .. identifier, { content = content })
            else
                local errorMsg = "HTTP Error: " .. tostring(code)
                linda:send('error_' .. identifier, { error = errorMsg })
            end
        end
    end)

    local main_lane_gen = lanes.gen('*', {
        package = {
            path = package.path,
            cpath = package.cpath,
        },
    },
    function(linda)
        while true do
            local key, val = linda:receive(0.2, 'request', 'shutdown')
            if key == 'shutdown' then
                break
            elseif key == 'request' and val then
                local taskType = val.taskType
                local fileUrl = val.url
                local filePath = val.filePath
                local identifier = val.identifier
                local tempFilePath = val.tempFilePath

                local success, laneOrErr = pcall(download_lane_gen, linda, taskType, fileUrl, filePath, identifier, tempFilePath)
                if not success then
                    linda:send('error_' .. identifier, { error = "Failed to start lane: " .. tostring(laneOrErr) })
                end
            end
        end
    end)

    local success, laneOrErr = pcall(main_lane_gen, linda)
    if success then
        _G['lanes.download_manager'] = { lane = laneOrErr, linda = linda }
    else
        print("Failed to start main lane:", laneOrErr)
    end
end

function DownloadManager:initialize(config)
    -- Create a new DownloadManager instance with merged configuration
    local manager = setmetatable({
        -- Queues and state
        downloadQueue = {},
        fetchQueue = {},
        downloadsInProgress = {},
        originalTable = {},
        fetchesInProgress = {},
        activeDownloads = 0,
        activeFetches = 0,
        
        -- Configuration
        config = mergeTables(defaultConfig, config or {}),
        
        -- Callbacks
        onCompleteCallback = nil,
        onProgressCallback = nil,
        
        -- State tracking
        isDownloading = false,
        isFetching = false,
        hasCompleted = false,
        totalFiles = 0,
        completedFiles = 0,
        lastCompletedFiles = 0,
        
        -- Batches
        pendingBatches = {},
        pendingFetchBatches = {},
        
        -- Lanes HTTP interface
        lanesHttp = _G['lanes.download_manager'].linda
    }, self)
    setmetatable(manager, self)
    return manager
end

function DownloadManager:queueDownloads(fileTable, onComplete, onProgress)
    table.insert(self.pendingBatches, {files = fileTable, onComplete = onComplete, onProgress = onProgress})

    self.originalTable = fileTable

    if not self.isDownloading then
        self:processNextBatch()
    end
end

function DownloadManager:processNextBatch()
    if #self.pendingBatches == 0 then
        return
    end

    local batch = table.remove(self.pendingBatches, 1)
    self.onCompleteCallback = batch.onComplete
    self.onProgressCallback = batch.onProgress

    self.hasCompleted = false
    self.totalFiles = 0
    self.completedFiles = 0
    self.downloadQueue = {}
    self.downloadsInProgress = {}
    self.activeDownloads = 0

    for index, file in ipairs(batch.files) do
        if not doesFileExist(file.path) or file.replace then
            file.index = index
            table.insert(self.downloadQueue, file)
            self.totalFiles = self.totalFiles + 1
        end
    end

    if self.totalFiles > 0 then
        self.isDownloading = true
        self:processQueue()
    else
        self:completeBatch()
    end
end

function DownloadManager:completeBatch()
    if self.hasCompleted then
        return
    end
    self.hasCompleted = true
    self.isDownloading = false
    if self.onCompleteCallback and #self.downloadQueue == 0 then
        self.onCompleteCallback(self.completedFiles > 0, {lastCompletedFiles = self.lastCompletedFiles, originalTable = self.originalTable})
    end
    self:processNextBatch()
end

function DownloadManager:processQueue()
    while self.activeDownloads < self.config.maxConcurrentDownloads and #self.downloadQueue > 0 do
        local file = table.remove(self.downloadQueue, 1)
        if file then
            self.activeDownloads = self.activeDownloads + 1
            self:downloadFile(file)
        end
    end
end

function DownloadManager:downloadFile(file)
    local identifier = file.index or tostring(file.url)

    local tempFilePath = nil
    if self.config and self.config.tempDir and self.config.tempDir ~= "" then
        local basename = file.path:match("([^/\\]+)$")
        local sep = (self.config.tempDir:sub(-1):match("[/\\]") and "" or "\\")
        tempFilePath = self.config.tempDir .. sep .. basename
    end

    self.lanesHttp:send('request', {
        taskType = "download",
        url = file.url,
        filePath = file.path,
        identifier = identifier,
        tempFilePath = tempFilePath
    })

    self.downloadsInProgress[identifier] = file
end

function DownloadManager:updateDownloads()
    local linda = self.lanesHttp
    local downloadsToRemove = {}

    for identifier, file in pairs(self.downloadsInProgress) do
        local progressKey = 'progress_' .. identifier
        local completedKey = 'completed_' .. identifier
        local errorKey = 'error_' .. identifier

        local key, val = linda:receive(0, completedKey, errorKey, progressKey)
        if key and val then
            if key == completedKey then
                -- Send a final 100% progress update before completing
                if self.onProgressCallback and val.total > 0 then
                    self.onProgressCallback({
                        identifier = identifier,
                        downloaded = val.total, -- Force to total for 100%
                        total = val.total,
                        fileProgress = 100, -- Explicitly set to 100%
                        overallProgress = ((self.completedFiles + 1) / self.totalFiles) * 100,
                    }, file)
                end
                
                self.completedFiles = self.completedFiles + 1
                self.activeDownloads = self.activeDownloads - 1

                self.lastCompletedFiles = self.completedFiles

                downloadsToRemove[identifier] = true
                self:processQueue()
            elseif key == errorKey then
                self.completedFiles = self.completedFiles + 1
                self.activeDownloads = self.activeDownloads - 1
                downloadsToRemove[identifier] = true
                self:processQueue()
            elseif key == progressKey then
                local fileProgress = 0
                if val.total > 0 then
                    fileProgress = (val.downloaded / val.total) * 100
                    -- Cap at 99% until actually complete
                    if fileProgress > 99 and fileProgress < 100 then
                        fileProgress = 99
                    end
                else
                    -- For unknown total size, estimate progress
                    fileProgress = val.downloaded > 0 and 50 or 0
                end

                local overallProgress = ((self.completedFiles + (val.total > 0 and (val.downloaded / val.total) or 0.5)) / self.totalFiles) * 100

                if self.onProgressCallback then
                    self.onProgressCallback({
                        identifier = identifier,
                        downloaded = val.downloaded,
                        total = val.total,
                        fileProgress = fileProgress,
                        overallProgress = overallProgress,
                    }, file)
                end
            end
        end
    end

    for identifier in pairs(downloadsToRemove) do
        self.downloadsInProgress[identifier] = nil
    end

    if self.activeDownloads == 0 and #self.downloadQueue == 0 and not self.hasCompleted then
        self:completeBatch()
    end
end

function DownloadManager:queueFetch(url, onComplete)
    table.insert(self.fetchQueue, { url = url, callback = onComplete })
    if not self.isFetching then
        self:processFetchQueue()
    end
end

function DownloadManager:processFetchQueue()
    while self.activeFetches < self.config.maxConcurrentDownloads and #self.fetchQueue > 0 do
        local fetch = table.remove(self.fetchQueue, 1)
        self.activeFetches = self.activeFetches + 1
        self:fetchData(fetch, function(decodedData)
            if fetch.callback then
                fetch.callback(decodedData)
            end

            self.activeFetches = self.activeFetches - 1

            if #self.fetchQueue > 0 then
                self:processFetchQueue()
            else
                if self.activeFetches == 0 then
                    self:completeFetchBatch()
                end
            end
        end)
    end
end

function DownloadManager:completeFetchBatch()
    self.isFetching = false
    if #self.fetchQueue > 0 then
        self:processFetchQueue()
    end
end

function DownloadManager:fetchData(fetch, onComplete)
    local identifier = fetch.identifier or tostring(fetch.url)
    local linda = self.lanesHttp

    linda:send('request', {
        taskType = "fetch",
        url = fetch.url,
        identifier = identifier
    })

    self.fetchesInProgress[identifier] = fetch

    fetch.onComplete = onComplete
end

function DownloadManager:updateFetches()
    local linda = self.lanesHttp
    local fetchesToRemove = {}

    for identifier, fetch in pairs(self.fetchesInProgress) do
        local completedKey = 'completed_' .. identifier
        local errorKey = 'error_' .. identifier

        local key, val = linda:receive(0, completedKey, errorKey)
        if key and val then
            if key == completedKey then
                local content = val.content
                local success, decoded = pcall(decodeJson, content)
                if success and decoded and type(decoded) == "table" then
                    fetch.onComplete(decoded)
                else
                    print("Failed to decode JSON or not a table:", content)
                end
                fetchesToRemove[identifier] = true
            elseif key == errorKey then
                print("Error fetching data:", val.error)
                fetchesToRemove[identifier] = true
            end
        end
    end

    for identifier in pairs(fetchesToRemove) do
        self.fetchesInProgress[identifier] = nil
    end

    if self.activeFetches == 0 and #self.fetchQueue == 0 and not self.isFetching then
        self.isFetching = false
    end
end

function DownloadManager:uninitialize()
    local g = _G['lanes.download_manager']
    if g then
        pcall(function()
            if g.linda then g.linda:send('shutdown', true) end
        end)
        local lane = g.lane
        if lane and type(lane.join) == "function" then
            pcall(function() lane:join() end)
        end
        _G['lanes.download_manager'] = nil
    end
    self.lanesHttp = nil
end

return DownloadManager