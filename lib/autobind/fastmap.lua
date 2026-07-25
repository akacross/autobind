--[[
    autobind.fastmap — FastMap/MiniMap subsystem split out of autobind.lua.
    Loaded with require() into the same Lua state as the main script.

    De-globalized: every function here is module-local; the entry reaches
    the public surface through the returned M table (renderMap,
    fastmapIconSizesUpdate). Shared map state (customMapData, FastMap,
    baseSize, menu, imguiTextures, ...) still lives in autobind.lua as
    globals and is read at call time.
]]

local ffi = require('ffi')

local M = { _VERSION = '0.2.5' }

-- autobind.capture loads after this module in the entry sequence, so it
-- can't be top-required here; resolved on first use (a cache hit — the
-- gangzone overlay only draws long after all modules are loaded)
local captureM
local function capture()
    captureM = captureM or require('autobind.capture')
    return captureM
end

-- MiniMap rotate-with-camera state, set per frame by renderMap and read by
-- the coordinate/render helpers below. Module-owned; not visible outside.
local currentMapRotationEnabled = false
local currentMapRotationCenterX, currentMapRotationCenterY = nil, nil

ffi.cdef[[
    typedef int int32_t;

    typedef struct { float x, y, z; } CVector;
    typedef struct { uint8_t r, g, b, a; } CRGBA;
    typedef uint32_t eBlipColour;
    typedef int8_t   eRadarSprite;
    typedef uint16_t e3dMarkerType;

    typedef struct {
        float rightX, rightY, rightZ;
        float upX,    upY,    upZ;
        float atX,    atY,    atZ;
        float posX,   posY,   posZ;
        float _pad[6];
    } CMatrix;

    struct tRadarTrace {
        eBlipColour m_nColour; 
        uint32_t    m_nEntityHandle;
        CVector     m_vPosition;
        uint16_t    m_nCounter;
        float       m_fSphereRadius;
        uint16_t    m_nBlipSize;
        union {
            struct CEntryExit* m_pEntryExit;
            uint32_t           m_EntryExitPoolInd;
        };
        eRadarSprite m_nBlipSprite;
        uint8_t      m_Flags1;
        uint8_t      m_Flags2;
        uint8_t      _pad0;
    };

    struct stGangzone {
		float fPosition[4];
		uint32_t dwColor;
		uint32_t dwAltColor;
	};

	struct stGangzonePool {
		struct stGangzone *pGangzone[1024];
		int iIsListed[1024];
	};

    struct st3dMarker {
        CMatrix     m_Mat;
        void*       m_Atomic;
        void*       m_Material;
        e3dMarkerType m_Type;
        bool        m_IsInUse;
        bool        m_IsActive;
        uint32_t    m_ID;
        CRGBA       m_Color;
        uint16_t    m_PulsePeriod;
        int16_t     m_RotateRate;
        uint32_t    m_StartTime;
        float       m_PulseFraction;
        float       m_StdSize;
        float       m_Size;
        float       m_Brightness;
        float       m_DistToCam2D;
        CVector     m_Normal;
        uint16_t    m_LastMapReadX;
        uint16_t    m_LastMapReadY;
        float       m_LastMapReadResultZ;
        float       m_RoofHeight;
        CVector     m_LastPosition;
        uint32_t    m_OnScreenTestTime;
    };

    struct stCheckpoint {
        uint16_t    m_Type;
        bool        m_IsUsed;
        bool        m_RotFlag;
        int32_t     m_ID;
        CRGBA       m_Colour;
        uint16_t    m_PulsePeriod;
        int16_t     m_RotateRate;
        CVector     m_Pos;
        CVector     m_Fwd;
        float       m_PulseFraction;
        float       m_Size;
        float       m_DistToCam2D;
        float       m_MultiSize;
    };
]]

local markersBase = ffi.cast("struct st3dMarker*", 0xC7DD58)
local function get3dMarker(index) 
    if index >= 0 and index < 32 then 
        return markersBase[index] 
    end 
end

local checkpointsBase = ffi.cast("struct stCheckpoint*", 0xC7F158)
local function getCheckpoint(index) 
    if index >= 0 and index < 32 then 
        return checkpointsBase[index]
    end 
end

local ICONS_ATLAS = {
    -- 4096x128, not the original 4094x68: both dims must be power-of-two or
    -- D3D9 decompresses+rescales the mipmapped texture at load (that rescale
    -- cost 73ms create at 4096x68 vs ~4ms for the POT maps). sa_map_icons
    -- .dds and its .png fallback are both padded to 4096x128 (icons stay at
    -- top-left, x<=4091, y<=65). UVs are x/W, y/H, so these must equal the
    -- loaded texture's dimensions for either file.
    atlas_sizes = { { 4096, 128 } },
    cell_size = { 64, 64 },
    padding = 2,
    first_id = 2,
}

local function fastmapIconSizesUpdate(mapName)
    for key, value in pairs(customMapData[mapName].sizes) do
        value[0] = FastMap.IconSizes[key][0] * (customMapData[mapName].zoom[0] * FastMap.IconScale[0])
    end
end

local function ImRotate(vec, cos_a, sin_a)
    return imgui.ImVec2(
        vec.x * cos_a - vec.y * sin_a,
        vec.x * sin_a + vec.y * cos_a
    )
end

local CCamera = ffi.cast("void*", 0xB6F028)
local Find3rdPersonCamTargetVector = ffi.cast(
    "void (__thiscall*)(void*, float, float, float, float, float*, float*)",
    0x514970
)

local scratch_cam   = ffi.new("float[3]")
local scratch_point = ffi.new("float[3]")
local scratch_src   = ffi.new("float[3]")

local function getPointAtAndCamera(range)
    -- The CCamera routine (0x514970) reads live camera state and faults if
    -- called before the player/world exists (connect or spawn screen), or on
    -- the moondev desktop runtime where calling game functions by address is
    -- fatal (the address region is zero-filled).
    if MOONDEV or not doesCharExist(PLAYER_PED) then
        return 0, 0, 0, 0, 0, 0
    end
    Find3rdPersonCamTargetVector(
        CCamera,
        range or 15.0,
        scratch_src[0], scratch_src[1], scratch_src[2],
        scratch_cam,
        scratch_point
    )
    return scratch_point[0], scratch_point[1], scratch_point[2],
           scratch_cam[0],   scratch_cam[1],   scratch_cam[2]
end

local function getGameRadarOrientation()
    if not doesCharExist(PLAYER_PED) then
        return 0 -- no rotation offset until the player has spawned
    end
    local targetCamX, targetCamY, targetCamZ, camCoordX, camCoordY, camCoordZ = getPointAtAndCamera()
    local angle = getHeadingFromVector2d(targetCamX - camCoordX, targetCamY - camCoordY)
    local rad = math.rad(angle)
    if rad < -math.pi then
        rad = rad + 2 * math.pi
    elseif rad > math.pi then
        rad = rad - 2 * math.pi
    end
    return rad
end
  
local function convertGameToImGuiMapCoords(gameX, gameY, zoom)
    local tileGridSize = baseSize[0] * 12 * zoom
    local margin = tileGridSize * (mapOuterMarginSizeInTiles / 12)
    
    local normalizedX = (gameX + 3000) / 6000
    local normalizedY = (gameY + 3000) / 6000
    
    local mapX = margin + normalizedX * tileGridSize
    local mapY = margin + (1 - normalizedY) * tileGridSize
    
    return mapX, mapY
end

local function convertGameCoordsToImGuiMapCoords(gameX, gameY, centerX, centerY, zoom)
    local mapX, mapY = convertGameToImGuiMapCoords(gameX, gameY, zoom)

    local cx, cy = centerX, centerY
    if (cx == nil or cy == nil) and currentMapRotationEnabled and currentMapRotationCenterX ~= nil and currentMapRotationCenterY ~= nil then
        cx, cy = currentMapRotationCenterX, currentMapRotationCenterY
    end

    if currentMapRotationEnabled and cx ~= nil and cy ~= nil then
        local centerMapX, centerMapY = convertGameToImGuiMapCoords(cx, cy, zoom)

        local relX = mapX - centerMapX
        local relY = mapY - centerMapY

        local ang = getGameRadarOrientation()
        local cos_a = math.cos(ang)
        local sin_a = math.sin(ang)
        local rotated = ImRotate(imgui.ImVec2(relX, relY), cos_a, sin_a)

        return centerMapX + rotated.x, centerMapY + rotated.y
    end

    return mapX, mapY
end

local function convertImGuiMapCoordsToGameCoords(x, y, scrollX, scrollY, windowPos, zoom)
    local mapX = x + scrollX - windowPos.x
    local mapY = y + scrollY - windowPos.y

    local tileGridSize = baseSize[0] * 12 * zoom
    local margin = tileGridSize * (mapOuterMarginSizeInTiles / 12)

    local normX = (mapX - margin) / tileGridSize
    local normY = 1 - (mapY - margin) / tileGridSize

    if normX < 0 then normX = 0 elseif normX > 1 then normX = 1 end
    if normY < 0 then normY = 0 elseif normY > 1 then normY = 1 end

    local gameX = normX * 6000 - 3000
    local gameY = normY * 6000 - 3000
    return gameX, gameY
end

local function calculateEdgeOfScreen(windowPos, half, screenX, screenY)
    local winLeft = windowPos.x
    local winTop = windowPos.y
    local winRight = winLeft + imgui.GetWindowWidth()
    local winBottom = winTop + imgui.GetWindowHeight()
    local centerX = screenX + half
    local centerY = screenY + half
    local inside = centerX - half >= winLeft and centerX + half <= winRight and centerY - half >= winTop and centerY + half <= winBottom
    if not inside then
        local cx = (winLeft + winRight) / 2
        local cy = (winTop + winBottom) / 2
        local dx = centerX - cx
        local dy = centerY - cy
        if not (dx == 0 and dy == 0) then
            local tx = math.huge
            if dx > 0 then tx = (winRight - cx) / dx elseif dx < 0 then tx = (winLeft - cx) / dx end
            local ty = math.huge
            if dy > 0 then ty = (winBottom - cy) / dy elseif dy < 0 then ty = (winTop - cy) / dy end
            local candYatTx = cy + tx * dy
            local candXatTy = cx + ty * dx
            local hitX = tx ~= math.huge and candYatTx >= winTop and candYatTx <= winBottom
            local hitY = ty ~= math.huge and candXatTy >= winLeft and candXatTy <= winRight
            local ix, iy
            if hitX and (not hitY or tx < ty) then
                ix = (dx > 0) and (winRight - half) or (winLeft + half)
                iy = candYatTx
                if iy < winTop + half then iy = winTop + half end
                if iy > winBottom - half then iy = winBottom - half end
            elseif hitY then
                iy = (dy > 0) and (winBottom - half) or (winTop + half)
                ix = candXatTy
                if ix < winLeft + half then ix = winLeft + half end
                if ix > winRight - half then ix = winRight - half end
            else
                ix = math.max(winLeft + half, math.min(centerX, winRight - half))
                iy = math.max(winTop + half, math.min(centerY, winBottom - half))
            end
            screenX = ix - half
            screenY = iy - half
            return screenX, screenY
        end
    end 
    return screenX, screenY
end

local function fastmapZoomAndDrag(name)
    if name == "MiniMap" then return end

    local mapData = customMapData[name]
    if imgui.IsWindowHovered() then
        local wheel = imgui.GetIO().MouseWheel
        if wheel ~= 0 then
            local windowPos = imgui.GetWindowPos()
            local scrollX = imgui.GetScrollX()
            local scrollY = imgui.GetScrollY()
      
            local cursorPosX = mousePos.x - windowPos.x + scrollX
            local cursorPosY = mousePos.y - windowPos.y + scrollY
      
            local tileGridSize = baseSize[0] * 12 * mapData.zoom[0]
            local contentSize = (baseSize[0] * mapData.zoom[0]) * (12 + 2 * mapOuterMarginSizeInTiles)
            mapData.zoomAnchorCursorX = mousePos.x - windowPos.x
            mapData.zoomAnchorCursorY = mousePos.y - windowPos.y
            mapData.zooming[0] = true
      
            local factor = math.pow(1.15, wheel)
            local target = mapData.targetZoom[0] * factor
            if target < mapData.minZoom[0] then target = mapData.minZoom[0] end
            if target > mapData.maxZoom[0] then target = mapData.maxZoom[0] end
            mapData.targetZoom[0] = target
        end
  
        if mapData.zooming[0] then
            local io = imgui.GetIO()
            local dt = io.DeltaTime
            local smooth = 1 - math.exp(-12 * (dt > 0 and dt or 0.016))

            local oldZoom = mapData.zoom[0]
            local newZoom = lerp(oldZoom, mapData.targetZoom[0], smooth)
            mapData.zoom[0] = newZoom

            local oldContentWidth = (baseSize[0] * oldZoom) * (12 + 2 * mapOuterMarginSizeInTiles)
            local curScrollX = imgui.GetScrollX()
            local curScrollY = imgui.GetScrollY()
            local uX = (curScrollX + mapData.zoomAnchorCursorX) / oldContentWidth
            local uY = (curScrollY + mapData.zoomAnchorCursorY) / oldContentWidth

            local newContentWidth = (baseSize[0] * newZoom) * (12 + 2 * mapOuterMarginSizeInTiles)
            local newScrollX = (uX * newContentWidth) - mapData.zoomAnchorCursorX
            local newScrollY = (uY * newContentWidth) - mapData.zoomAnchorCursorY

            local winW = imgui.GetWindowWidth()
            local winH = imgui.GetWindowHeight()
            local maxScrollX = math.max(0, newContentWidth - winW)
            local maxScrollY = math.max(0, newContentWidth - winH)
            if newScrollX < 0 then newScrollX = 0 elseif newScrollX > maxScrollX then newScrollX = maxScrollX end
            if newScrollY < 0 then newScrollY = 0 elseif newScrollY > maxScrollY then newScrollY = maxScrollY end

            imgui.SetScrollX(newScrollX)
            imgui.SetScrollY(newScrollY)

            if math.abs(mapData.zoom[0] - mapData.targetZoom[0]) < 0.0005 then
                mapData.zoom[0] = mapData.targetZoom[0]
                mapData.zooming[0] = false
            end
            fastmapIconSizesUpdate(name)
        end
  
        if imgui.IsMouseDown(0) then
            menu.FastMap.dragging[0] = false
            if not isDragging[0] then
                isDragging[0] = true
                lastMouseX[0] = mousePos.x
                lastMouseY[0] = mousePos.y
            else
                local deltaX = mousePos.x - lastMouseX[0]
                local deltaY = mousePos.y - lastMouseY[0]
            
                local sx = imgui.GetScrollX() - deltaX
                local sy = imgui.GetScrollY() - deltaY
                local contentWidth = (baseSize[0] * mapData.zoom[0]) * (12 + 2 * mapOuterMarginSizeInTiles)
                local maxScrollX = math.max(0, contentWidth - imgui.GetWindowWidth())
                local maxScrollY = math.max(0, contentWidth - imgui.GetWindowHeight())
                if sx < 0 then sx = 0 elseif sx > maxScrollX then sx = maxScrollX end
                if sy < 0 then sy = 0 elseif sy > maxScrollY then sy = maxScrollY end
                imgui.SetScrollX(sx)
                imgui.SetScrollY(sy)
            
                lastMouseX[0] = mousePos.x
                lastMouseY[0] = mousePos.y
            end
        else
            isDragging[0] = false
            imgui_funcs.resetCurrentWindowDragging()
            menu.FastMap.dragging[0] = true
        end
    end    
end

local centerToMapPosition = function(mapX, mapY, name)
    local winSize = imgui.GetWindowSize()
            
    local scrollX = mapX - (winSize.x / 2)
    local scrollY = mapY - (winSize.y / 2)
            
    local contentWidth = (baseSize[0] * customMapData[name].zoom[0]) * (12 + 2 * mapOuterMarginSizeInTiles)
    local maxScrollX = math.max(0, contentWidth - winSize.x)
    local maxScrollY = math.max(0, contentWidth - winSize.y)
    if scrollX < 0 then scrollX = 0 elseif scrollX > maxScrollX then scrollX = maxScrollX end
    if scrollY < 0 then scrollY = 0 elseif scrollY > maxScrollY then scrollY = maxScrollY end
    imgui.SetScrollX(scrollX)
    imgui.SetScrollY(scrollY)
end

local function fastmapCenterOnPlayer(mapX, mapY, name)
    if name == "FastMap" and not centerPlayerOnMap[0] then
        centerToMapPosition(mapX, mapY, name)
        centerPlayerOnMap[0] = true
    elseif name == "MiniMap" then
        centerToMapPosition(mapX, mapY, name)
    end
end

local function setWayPointOnMap(scrollX, scrollY, windowPos, name)
    if name == "MiniMap" then return end
    local mapData = customMapData[name]
    if imgui.IsMouseClicked(1, false) then
        FastMap.Waypoint[0] = not FastMap.Waypoint[0]
        if FastMap.Waypoint[0] then
            local x, y = convertImGuiMapCoordsToGameCoords(mousePos.x, mousePos.y, scrollX, scrollY, windowPos, mapData.zoom[0])
            FastMap.WaypointPos.x = x
            FastMap.WaypointPos.y = y
            placeWaypoint(x, y, 0)
        else
            removeWaypoint()
        end
    end
end

local function fastmapRenderMap(drawList, scrollX, scrollY, windowPos, name)
    if getActiveInterior() ~= 0 and name == "MiniMap" then
        return
    end

    -- on-demand: the HD map only loads once the toggle actually needs it
    waitAndLoadTexture(FastMap.UseHD[0] and "mapHD" or "map")

    local texture = imguiTextures[FastMap.UseHD[0] and "mapHD" or "map"]
    if not texture then
        return
    end

    local borderSize = menu[name].borderSize[0]
    local mapData = customMapData[name]
    local rows, cols = 12, 12
    local atlas_w = cols * baseSize[0]
    local atlas_h = rows * baseSize[0]
    local tSize = baseSize[0] * mapData.zoom[0]
    local M = mapOuterMarginSizeInTiles
    local totalTiles = 12 + 2 * M
    local cp0 = imgui.GetCursorPos()
    if currentMapRotationEnabled then
        if drawList and drawList.AddImageQuad ~= nil then
            local winSize = imgui.GetWindowSize()
            local rx_min = math.max(0, math.floor((scrollX - cp0.x) / tSize) - 2)
            local ry_min = math.max(0, math.floor((scrollY - cp0.y) / tSize) - 2)
            local rx_max = math.min(totalTiles - 1, math.floor((scrollX + winSize.x - cp0.x) / tSize) + 2)
            local ry_max = math.min(totalTiles - 1, math.floor((scrollY + winSize.y - cp0.y) / tSize) + 2)

            local pivotMapX, pivotMapY = convertGameToImGuiMapCoords(currentMapRotationCenterX, currentMapRotationCenterY, mapData.zoom[0])
            local px = pivotMapX - scrollX + windowPos.x
            local py = pivotMapY - scrollY + windowPos.y
            local ang = getGameRadarOrientation()
            local cos_a = math.cos(ang)
            local sin_a = math.sin(ang)
            local function rotpt(x, y)
                local dx = x - px
                local dy = y - py
                return px + dx * cos_a - dy * sin_a, py + dx * sin_a + dy * cos_a
            end

            for ry = ry_min, ry_max do
                for rx = rx_min, rx_max do
                    local x0 = cp0.x + rx * tSize
                    local y0 = cp0.y + ry * tSize
                    local x1 = x0 + tSize
                    local y1 = y0 + tSize

                    local s1x = x0 - scrollX + windowPos.x
                    local s1y = y0 - scrollY + windowPos.y
                    local s2x = x1 - scrollX + windowPos.x
                    local s2y = y0 - scrollY + windowPos.y
                    local s3x = x1 - scrollX + windowPos.x
                    local s3y = y1 - scrollY + windowPos.y
                    local s4x = x0 - scrollX + windowPos.x
                    local s4y = y1 - scrollY + windowPos.y

                    local p1x, p1y = rotpt(s1x, s1y)
                    local p2x, p2y = rotpt(s2x, s2y)
                    local p3x, p3y = rotpt(s3x, s3y)
                    local p4x, p4y = rotpt(s4x, s4y)

                    if rx >= M and rx < M + 12 and ry >= M and ry < M + 12 then
                        local c = rx - M
                        local r = ry - M
                        local u0 = (c * baseSize[0]) / atlas_w
                        local v0 = (r * baseSize[0]) / atlas_h
                        local u1 = ((c + 1) * baseSize[0]) / atlas_w
                        local v1 = ((r + 1) * baseSize[0]) / atlas_h
                        drawList:AddImageQuad(
                            texture,
                            imgui.ImVec2(p1x, p1y),
                            imgui.ImVec2(p2x, p2y),
                            imgui.ImVec2(p3x, p3y),
                            imgui.ImVec2(p4x, p4y),
                            imgui.ImVec2(u0, v0),
                            imgui.ImVec2(u1, v0),
                            imgui.ImVec2(u1, v1),
                            imgui.ImVec2(u0, v1)
                        )
                    else
                        drawList:AddImageQuad(
                            texture,
                            imgui.ImVec2(p1x, p1y),
                            imgui.ImVec2(p2x, p2y),
                            imgui.ImVec2(p3x, p3y),
                            imgui.ImVec2(p4x, p4y),
                            imgui.ImVec2(fastmapOceanOffsets.x, fastmapOceanOffsets.y),
                            imgui.ImVec2(fastmapOceanOffsets.z, fastmapOceanOffsets.y),
                            imgui.ImVec2(fastmapOceanOffsets.z, fastmapOceanOffsets.w),
                            imgui.ImVec2(fastmapOceanOffsets.x, fastmapOceanOffsets.w)
                        )
                    end
                end
            end
            return
        end
    end
    do
        -- Draw tiles through the DRAWLIST, not imgui.Image widgets: this is
        -- the non-rotated path (FastMap + FixedNorth MiniMap), and it used
        -- to submit up to 144 full widgets per frame. ImGui 1.92 made
        -- per-item overhead much higher and its item layout snaps tile
        -- positions per frame (the "map jitter" after the 1.72→1.92 mimgui
        -- upgrade). AddImage draws at exact float screen coords — same math
        -- the rotated AddImageQuad branch above already uses — so it's both
        -- cheaper and stable. Scroll extent still comes from the Dummy in
        -- renderMap, so dropping the widgets doesn't shrink the region.
        local winSize = imgui.GetWindowSize()
        local rx_min = math.max(0, math.floor((scrollX - cp0.x) / tSize))
        local ry_min = math.max(0, math.floor((scrollY - cp0.y) / tSize))
        local rx_max = math.min(totalTiles - 1, math.floor((scrollX + winSize.x - cp0.x) / tSize))
        local ry_max = math.min(totalTiles - 1, math.floor((scrollY + winSize.y - cp0.y) / tSize))
        for ry = ry_min, ry_max do
            for rx = rx_min, rx_max do
                local sx0 = (cp0.x + rx * tSize) - scrollX + windowPos.x
                local sy0 = (cp0.y + ry * tSize) - scrollY + windowPos.y
                local pmin = imgui.ImVec2(sx0, sy0)
                local pmax = imgui.ImVec2(sx0 + tSize, sy0 + tSize)
                if rx >= M and rx < M + 12 and ry >= M and ry < M + 12 then
                    local c = rx - M
                    local r = ry - M
                    local u0 = (c * baseSize[0]) / atlas_w
                    local v0 = (r * baseSize[0]) / atlas_h
                    local u1 = ((c + 1) * baseSize[0]) / atlas_w
                    local v1 = ((r + 1) * baseSize[0]) / atlas_h
                    drawList:AddImage(
                        texture,
                        pmin, pmax,
                        imgui.ImVec2(u0, v0),
                        imgui.ImVec2(u1, v1)
                    )
                else
                    drawList:AddImage(
                        texture,
                        pmin, pmax,
                        imgui.ImVec2(fastmapOceanOffsets.x, fastmapOceanOffsets.y),
                        imgui.ImVec2(fastmapOceanOffsets.z, fastmapOceanOffsets.w)
                    )
                end
            end
        end
    end
end

-- scratch color reused across every zone every frame (was a fresh table
-- per zone per frame — with a full pool that's up to 1024 allocations)
local gzScratchColor = {r = 0, g = 0, b = 0, a = 0.6}

local function fastmapGangzones(drawList, scrollX, scrollY, windowPos, name)
    local mapData = customMapData[name]
    local gangZoneData = capture().refreshGangZonePool()
    if gangZoneData then
        local currentTime = os.clock()
        local flashFactor = (math.sin(currentTime * math.pi * 2) + 1) / 2

        for i = 0, 1023 do
            if gangZoneData.iIsListed[i] ~= 0 and gangZoneData.pGangzone[i] ~= nil then
                local pos = gangZoneData.pGangzone[i].fPosition
                local mainColor = colors.convertColor(gangZoneData.pGangzone[i].dwColor, true, true)
                local altColor = colors.convertColor(gangZoneData.pGangzone[i].dwAltColor or gangZoneData.pGangzone[i].dwColor, true, true)

                local currentColor = gzScratchColor
                currentColor.r = mainColor.r + (altColor.r - mainColor.r) * flashFactor
                currentColor.g = mainColor.g + (altColor.g - mainColor.g) * flashFactor
                currentColor.b = mainColor.b + (altColor.b - mainColor.b) * flashFactor
                currentColor.a = mainColor.a or 0.6
            
                local minX, maxX = math.min(pos[0], pos[2]), math.max(pos[0], pos[2])
                local minY, maxY = math.min(pos[1], pos[3]), math.max(pos[1], pos[3])
                if currentMapRotationEnabled then
                    local x1, y1 = convertGameCoordsToImGuiMapCoords(minX, minY, nil, nil, mapData.zoom[0])
                    local x2, y2 = convertGameCoordsToImGuiMapCoords(maxX, minY, nil, nil, mapData.zoom[0])
                    local x3, y3 = convertGameCoordsToImGuiMapCoords(maxX, maxY, nil, nil, mapData.zoom[0])
                    local x4, y4 = convertGameCoordsToImGuiMapCoords(minX, maxY, nil, nil, mapData.zoom[0])

                    local p1 = imgui.ImVec2(x1 - scrollX + windowPos.x, y1 - scrollY + windowPos.y)
                    local p2 = imgui.ImVec2(x2 - scrollX + windowPos.x, y2 - scrollY + windowPos.y)
                    local p3 = imgui.ImVec2(x3 - scrollX + windowPos.x, y3 - scrollY + windowPos.y)
                    local p4 = imgui.ImVec2(x4 - scrollX + windowPos.x, y4 - scrollY + windowPos.y)

                    local col = imgui.GetColorU32Vec4(imgui.ImVec4(
                        currentColor.b,
                        currentColor.g,
                        currentColor.r,
                        currentColor.a
                    ))
                    drawList:AddTriangleFilled(p1, p2, p3, col)
                    drawList:AddTriangleFilled(p1, p3, p4, col)
                else
                    local x1, y1 = convertGameCoordsToImGuiMapCoords(minX, minY, nil, nil, mapData.zoom[0])
                    local x2, y2 = convertGameCoordsToImGuiMapCoords(maxX, maxY, nil, nil, mapData.zoom[0])

                    local screenX1 = x1 - scrollX + windowPos.x
                    local screenY1 = y1 - scrollY + windowPos.y
                    local screenX2 = x2 - scrollX + windowPos.x
                    local screenY2 = y2 - scrollY + windowPos.y

                    drawList:AddRectFilled(
                        imgui.ImVec2(screenX1, screenY1),
                        imgui.ImVec2(screenX2, screenY2),
                        imgui.GetColorU32Vec4(imgui.ImVec4(
                            currentColor.b,
                            currentColor.g,
                            currentColor.r,
                            currentColor.a
                        ))
                    )
                end
            end
        end
    end
end

local function fastmapIcons(drawList, scrollX, scrollY, windowPos, name)
    local mapData = customMapData[name]
    local borderSize = menu[name].borderSize[0]
    local size = mapData.sizes.Icon[0]
    if radarTrace ~= nil then
        local waypointFound = false
        for i = 0, 165 do
            local icon = radarTrace[i]

            --[[if icon.m_nBlipSprite == 0 and icon.m_vPosition.x ~= 0 and icon.m_vPosition.y ~= 0 and icon.m_vPosition.z ~= 0 and icon.m_nEntityHandle then
                print(icon.m_vPosition.x, icon.m_vPosition.y, icon.m_vPosition.z, icon.m_nBlipSprite, icon.m_nEntityHandle, icon.m_nBlipType)
                renderCheckpoint(drawList, scrollX, scrollY, windowPos, name, true, icon.m_vPosition.x, icon.m_vPosition.y, icon.m_vPosition.z, icon.m_nBlipSprite, {r = 255, g = 255, b = 255, a = 255})
            end]]

            if icon.m_nBlipSprite >= 2 and icon.m_nBlipSprite <= 63 and icon.m_nBlipSprite ~= 3 then
                for _, ignoreIcon in ipairs(ignoreMapIcons) do
                    if math.abs(icon.m_vPosition.x - ignoreIcon.x) < 1 and math.abs(icon.m_vPosition.y - ignoreIcon.y) < 1 then
                        goto continue
                    end
                end
                
                if icon.m_nBlipSprite == 41 then
                    waypointFound = true
                end

                --[[local RADAR_FLAGS1 = {
                    BRIGHT = 0x01, TRACKING = 0x02, SHORT_RANGE = 0x04, FRIENDLY = 0x08,
                    BLIP_REMAIN = 0x10, BLIP_FADE = 0x20, COORD_APPEARANCE_MASK = 0xC0
                }
                local RADAR_FLAGS2 = {
                    DISPLAY_MASK = 0x03, TYPE_MASK = 0x3C, TYPE_SHIFT = 2,
                    APPEARANCE_MASK = 0xC0, APPEARANCE_SHIFT = 6
                }

                local m_Flags1 = icon.m_Flags1
                local m_Flags2 = icon.m_Flags2

                print(m_Flags1, m_Flags2)

                for k, v in pairs(RADAR_FLAGS1) do
                    if m_Flags1 == v then
                        print(k)
                    end
                end

                for k, v in pairs(RADAR_FLAGS2) do
                    if m_Flags2 == v then
                        print(k)
                    end
                end]]

                local iconX, iconY = convertGameCoordsToImGuiMapCoords(icon.m_vPosition.x, icon.m_vPosition.y, nil, nil, mapData.zoom[0])
                local iconScreenX = iconX - scrollX + windowPos.x
                local iconScreenY = iconY - scrollY + windowPos.y
                if mapData.displayIconsOnEdge[0] then
                    local half = size / 2
                    iconScreenX, iconScreenY = calculateEdgeOfScreen(windowPos, half, iconScreenX, iconScreenY)
                end

                if imguiTextures.mapIcons ~= nil then
                    local u0, v0, u1, v1 = getTextureRect(ICONS_ATLAS, icon.m_nBlipSprite)
                    drawList:AddImage(
                        imguiTextures.mapIcons,
                        imgui.ImVec2(iconScreenX - (borderSize / 2), iconScreenY - (borderSize / 2)),
                        imgui.ImVec2(iconScreenX + size + (borderSize / 2), iconScreenY + size + (borderSize / 2)),
                        imgui.ImVec2(u0 or 0, v0 or 0),
                        imgui.ImVec2(u1 or 0, v1 or 0)
                    )
                end
            end
            ::continue::
        end
        if waypointFound ~= wasWaypointPlaced[0] then
            wasWaypointPlaced[0] = waypointFound
            FastMap.Waypoint[0] = waypointFound
        end
    end
end

local renderCheckpoint = function(drawList, scrollX, scrollY, windowPos, name, cpX, cpY, cpZ, cpType, cpColor)
    local mapData = customMapData[name]
    local size = mapData.sizes.Checkpoint[0]
    local borderSize = mapData.borderSizes.Checkpoint[0]

    local checkpointX, checkpointY = convertGameCoordsToImGuiMapCoords(cpX, cpY, nil, nil, mapData.zoom[0])
    local checkpointScreenX = checkpointX - scrollX + windowPos.x
    local checkpointScreenY = checkpointY - scrollY + windowPos.y
    local half = size / 2
    checkpointScreenX, checkpointScreenY = calculateEdgeOfScreen(windowPos, half, checkpointScreenX, checkpointScreenY)
    local checkpointColor = colors.convertColor(clr_FIND_COLOR, true, false)
    local _, _, playerZ = getCharCoordinates(PLAYER_PED)
    local dz = cpZ - playerZ
    local thrDownNeg = cpType == 1 and 0.85 or 0.5
    local thrUpPos = cpType == 1 and 5.12 or 5.5
    local cx, cy = checkpointScreenX + half, checkpointScreenY + half
    local fillCol = imgui.GetColorU32Vec4(imgui.ImVec4(cpColor.r / 255, cpColor.g / 255, cpColor.b / 255, cpColor.a / 255))
    if dz >= -thrUpPos and dz <= thrDownNeg then --middle
        drawList:AddRectFilled(
            imgui.ImVec2(checkpointScreenX, checkpointScreenY),
            imgui.ImVec2(checkpointScreenX + size, checkpointScreenY + size),
            fillCol
        )
        drawList:AddRect(
            imgui.ImVec2(checkpointScreenX - (borderSize / 2), checkpointScreenY - (borderSize / 2)),
            imgui.ImVec2(checkpointScreenX + size + (borderSize / 2), checkpointScreenY + size + (borderSize / 2)),
            imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, cpColor.a / 255)),
            0.0,
            0,
            borderSize
        )
    elseif dz < -thrUpPos then --up
        local p1 = imgui.ImVec2(cx, cy + half + 1.5)
        local p2 = imgui.ImVec2(cx - half - 1.5, cy - half)
        local p3 = imgui.ImVec2(cx + half + 1.5, cy - half)
        drawList:AddTriangleFilled(p1, p2, p3, fillCol)
        drawList:AddTriangle(p1, p2, p3, imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, cpColor.a / 255)), borderSize * 2)
    elseif dz > -thrDownNeg then --down
        local p1 = imgui.ImVec2(cx, cy - half - 1.5)
        local p2 = imgui.ImVec2(cx - half - 1.5, cy + half)
        local p3 = imgui.ImVec2(cx + half + 1.5, cy + half)
        drawList:AddTriangleFilled(p1, p2, p3, fillCol)
        drawList:AddTriangle(p1, p2, p3, imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, cpColor.a / 255)), borderSize * 2)
    end
end

local renderVehicle = function(drawList, scrollX, scrollY, windowPos, name, vX, vY, vZ)
    local mapData = customMapData[name]
    local size = mapData.sizes.Vehicle[0]
    local borderSize = mapData.borderSizes.Vehicle[0]
    local vehicleX, vehicleY = convertGameCoordsToImGuiMapCoords(vX, vY, nil, nil, mapData.zoom[0])
    local vehicleScreenX = vehicleX - scrollX + windowPos.x
    local vehicleScreenY = vehicleY - scrollY + windowPos.y
    local half = size / 2
    vehicleScreenX, vehicleScreenY = calculateEdgeOfScreen(windowPos, half, vehicleScreenX, vehicleScreenY)
    if vehicleScreenX == nil or vehicleScreenY == nil then return end
    local vehicleColor = colors.convertColor(clr_DD, true, false)
    local _, _, playerZ = getCharCoordinates(PLAYER_PED)
    local dz = vZ - playerZ
    local thrDown = 2.0 
    local thrUp = 4.0
    local cx = vehicleScreenX + half
    local cy = vehicleScreenY + half
    if dz >= -thrUp and dz <= thrDown then
        drawList:AddRectFilled(
            imgui.ImVec2(vehicleScreenX, vehicleScreenY),
            imgui.ImVec2(vehicleScreenX + size, vehicleScreenY + size),
            imgui.GetColorU32Vec4(imgui.ImVec4(vehicleColor.r, vehicleColor.g, vehicleColor.b, 0.5))
        )
        drawList:AddRect(
            imgui.ImVec2(vehicleScreenX - (borderSize / 2), vehicleScreenY - (borderSize / 2)),
            imgui.ImVec2(vehicleScreenX + size + (borderSize / 2), vehicleScreenY + size + (borderSize / 2)),
            imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 1.0)),
            0.0,
            0,
            borderSize
        )
    elseif dz < -thrUp then
        local p1 = imgui.ImVec2(cx, cy + half + 1.5)
        local p2 = imgui.ImVec2(cx - half - 1.5, cy - half)
        local p3 = imgui.ImVec2(cx + half + 1.5, cy - half)
        local fillCol = imgui.GetColorU32Vec4(imgui.ImVec4(vehicleColor.r, vehicleColor.g, vehicleColor.b, 0.5))
        drawList:AddTriangleFilled(p1, p2, p3, fillCol)
        drawList:AddTriangle(p1, p2, p3, imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 1.0)), borderSize * 2)
    elseif dz > thrDown then
        local p1 = imgui.ImVec2(cy and cx or cx, cy - half - 1.5)
        local p2 = imgui.ImVec2(cx - half - 1.5, cy + half)
        local p3 = imgui.ImVec2(cx + half + 1.5, cy + half)
        local fillCol = imgui.GetColorU32Vec4(imgui.ImVec4(vehicleColor.r, vehicleColor.g, vehicleColor.b, 0.5))
        drawList:AddTriangleFilled(p1, p2, p3, fillCol)
        drawList:AddTriangle(p1, p2, p3, imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 1.0)), borderSize * 2)
    end
end

local showAllPlayers = false

local renderPlayer = function(drawList, scrollX, scrollY, windowPos, name, pX, pY, pZ, color)
    local mapData = customMapData[name]
    local size = mapData.sizes.Player[0]
    local borderSize = mapData.borderSizes.Player[0]
    local playerX, playerY = convertGameCoordsToImGuiMapCoords(pX, pY, nil, nil, mapData.zoom[0])
    local playerScreenX = playerX - scrollX + windowPos.x
    local playerScreenY = playerY - scrollY + windowPos.y
    local half = size * 0.55
    playerScreenX, playerScreenY = calculateEdgeOfScreen(windowPos, half, playerScreenX, playerScreenY)
    if playerScreenX == nil or playerScreenY == nil then return end
    local playerColor = colors.convertColor(color, true, true)
    if showAllPlayers then -- only if its true
        playerColor.a = 0.8
    end
    if playerColor.a > 0 then
        local _, _, playerZ = getCharCoordinates(PLAYER_PED)
        local dz = pZ - playerZ
        local thrDown = 2.0
        local thrUp = 4.0
        local cx = playerScreenX + half
        local cy = playerScreenY + half
        if dz >= -thrUp and dz <= thrDown then
            drawList:AddRectFilled(
                imgui.ImVec2(playerScreenX, playerScreenY),
                imgui.ImVec2(playerScreenX + size, playerScreenY + size),
                imgui.GetColorU32Vec4(imgui.ImVec4(playerColor.r, playerColor.g, playerColor.b, playerColor.a)),
                borderSize
            )
            drawList:AddRect(
                imgui.ImVec2(playerScreenX - (borderSize / 2), playerScreenY - (borderSize / 2)),
                imgui.ImVec2(playerScreenX + size + (borderSize / 2), playerScreenY + size + (borderSize / 2)),
                imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, playerColor.a)),
                0.0,
                0,
                borderSize
            )
        elseif dz > -thrUp then
            local p1 = imgui.ImVec2(cx, cy - half - 1.5)
            local p2 = imgui.ImVec2(cx - half - 1.5, cy + half)
            local p3 = imgui.ImVec2(cx + half + 1.5, cy + half)
            local fillCol = imgui.GetColorU32Vec4(imgui.ImVec4(playerColor.r, playerColor.g, playerColor.b, playerColor.a))
            drawList:AddTriangleFilled(p1, p2, p3, fillCol)
            drawList:AddTriangle(p1, p2, p3, imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, playerColor.a)), borderSize * 2)
        elseif dz < thrDown then
            local p1 = imgui.ImVec2(cx, cy + half + 1.5)
            local p2 = imgui.ImVec2(cx - half - 1.5, cy - half)
            local p3 = imgui.ImVec2(cx + half + 1.5, cy - half)
            local fillCol = imgui.GetColorU32Vec4(imgui.ImVec4(playerColor.r, playerColor.g, playerColor.b, playerColor.a))
            drawList:AddTriangleFilled(p1, p2, p3, fillCol)
            drawList:AddTriangle(p1, p2, p3, imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, playerColor.a)), borderSize * 2)
        end
    end
end

local function fastmapCheckpoints(drawList, scrollX, scrollY, windowPos, name)
    for i = 0, 31 do
        local markerData = get3dMarker(i)
        local checkpointData = getCheckpoint(i)

        local mkX, mkY, mkZ = markerData.m_Mat._pad[0], markerData.m_Mat._pad[1], markerData.m_Mat._pad[2]
        local cpX, cpY, cpZ = checkpointData.m_Pos.x, checkpointData.m_Pos.y, checkpointData.m_Pos.z
        if not markerData.m_IsInUse and (mkX == nil or mkY == nil or mkZ == nil or (mkX == 0 or mkY == 0 or mkZ == 0)) or 
           not checkpointData.m_IsUsed and (cpX == nil or cpY == nil or cpZ == nil or (cpX == 0 or cpY == 0 or cpZ == 0)) then
            goto continue
        end

        renderCheckpoint(drawList, scrollX, scrollY, windowPos, name, mkX, mkY, mkZ, markerData.m_Type, markerData.m_Color)
        renderCheckpoint(drawList, scrollX, scrollY, windowPos, name, cpX, cpY, cpZ, checkpointData.m_Type, checkpointData.m_Colour)
        ::continue::
    end
end

local function fastmapVehicles(drawList, scrollX, scrollY, windowPos, name)
    for _, vehicle in ipairs(getAllVehicles()) do
        if getDriverOfCar(vehicle) == -1 and doesVehicleExist(vehicle) then
            local vX, vY, vZ = getCarCoordinates(vehicle)
            renderVehicle(drawList, scrollX, scrollY, windowPos, name, vX, vY, vZ)
        end
    end
end

local function fastmapPlayers(drawList, scrollX, scrollY, windowPos, name)
    local capturedIds = {}
    for _, data in ipairs(getVisiblePlayers(-1, "all")) do
        renderPlayer(drawList, scrollX, scrollY, windowPos, name, data.pos.x, data.pos.y, data.pos.z, data.playerColor)
        capturedIds[data.playerId] = true
    end

    for id, data in pairs(playerMarkers) do
        if capturedIds[id] or not data.active then
            goto continue
        end
        local playerColor = safeGetPlayerColor(id)
        renderPlayer(drawList, scrollX, scrollY, windowPos, name, data.x, data.y, data.z, playerColor)
        ::continue::
    end
end

-- static compass anchor points: hoisted out of fastmapCompass, which used
-- to rebuild this table (and 4 sub-tables) every frame per map window
local compassPoints = {
    {x = 0.0, y = 999999.0, label = 'N'},
    {x = 999999.0, y = 0.0, label = 'E'},
    {x = -999999.0, y = 0.0, label = 'W'},
    {x = 0.0, y = -999999.0, label = 'S'}
}

local function fastmapCompass(drawList, scrollX, scrollY, windowPos, name)
    local mapData = customMapData[name]
    local size = mapData.sizes.Compass[0]
    local borderSize = mapData.borderSizes.Compass[0]
    local half = size * 0.8
    local compass = compassPoints
    for i = 1, #compass do
        local c = compass[i]
        local mapX, mapY = convertGameCoordsToImGuiMapCoords(c.x, c.y, nil, nil, mapData.zoom[0])
        local x = mapX - scrollX + windowPos.x
        local y = mapY - scrollY + windowPos.y
        local left, top = calculateEdgeOfScreen(windowPos, half, x - half, y - half)
        local right = left + (half * 2)
        local bottom = top + (half * 2)
        drawList:AddRectFilled(imgui.ImVec2(left, top), imgui.ImVec2(right, bottom), imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 0.6)), borderSize)
        drawList:AddRect(imgui.ImVec2(left, top), imgui.ImVec2(right, bottom), imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, 1)), 3.0, 0, borderSize)
        local textSize = imgui.CalcTextSize(c.label)
        local textX = left + half - (textSize.x / 2) + 1
        local textY = top + half - (textSize.y / 2)
        drawList:AddText(imgui.ImVec2(textX, textY), imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, 1)), c.label)
    end
end

local function fastmapMainPlayer(drawList, mapX, mapY, scrollX, scrollY, windowPos, name)
    local mapData = customMapData[name]
    local borderSize = mapData.borderSizes.MainPlayer[0]
    local size = mapData.sizes.MainPlayer[0]
    local screenX = mapX - scrollX + windowPos.x
    local screenY = mapY - scrollY + windowPos.y

    screenX, screenY = calculateEdgeOfScreen(windowPos, size / 2, screenX, screenY)

    local selfColor = colors.convertColor(clr_GREY, true, false)
    local headingRad = -math.rad(getCharHeading(PLAYER_PED) + 90)
    if currentMapRotationEnabled then
        headingRad = headingRad + getGameRadarOrientation()
    end

    local cos_a = math.cos(headingRad)
    local sin_a = math.sin(headingRad)
    local function rot(x, y)
        return x * cos_a - y * sin_a, x * sin_a + y * cos_a
    end

    local L = size * 1.0
    local B = size * 1.0
    local W = size * 1.0

    local tipX, tipY = rot(L, 0)
    local leftX, leftY = rot(-B, -W)
    local rightX, rightY = rot(-B, W)

    local p1 = imgui.ImVec2(screenX + tipX, screenY + tipY)
    local p2 = imgui.ImVec2(screenX + leftX, screenY + leftY)
    local p3 = imgui.ImVec2(screenX + rightX, screenY + rightY)

    drawList:AddTriangleFilled(
        p1, p2, p3,
        imgui.GetColorU32Vec4(imgui.ImVec4(selfColor.r, selfColor.g, selfColor.b, 0.95))
    )
    drawList:AddTriangle(
        p1, p2, p3,
        imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 1.0)),
        borderSize
    )
end

local function renderMap(name)
    local mapData = customMapData[name]
    imgui.SetCursorPos(imgui.ImVec2(0, 0))
    imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, windowSpacing)
    if imgui.BeginChild("MapScrollRegion", mapData.childSize, false, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
        local childStartPos = imgui.GetCursorPos()
        local playerX, playerY, playerZ = getCharCoordinates(PLAYER_PED)
        if name == "MiniMap" then
            if not FastMap.FixedNorth[0] then
                currentMapRotationEnabled = true
                currentMapRotationCenterX = playerX
                currentMapRotationCenterY = playerY
            else
                currentMapRotationEnabled = false
                currentMapRotationCenterX, currentMapRotationCenterY = nil, nil
            end
        end
        fastmapZoomAndDrag(name)

        local drawList = imgui.GetWindowDrawList()
        local scrollX = imgui.GetScrollX()
        local scrollY = imgui.GetScrollY()
        local windowPos = imgui.GetWindowPos()
        local borderSize = menu[name].borderSize[0]
        local mapX, mapY = convertGameCoordsToImGuiMapCoords(playerX, playerY, playerX, playerY, mapData.zoom[0])
        fastmapCenterOnPlayer(mapX, mapY, name)
        setWayPointOnMap(scrollX, scrollY, windowPos, name)

        drawList:PushClipRect(imgui.ImVec2(windowPos.x + (borderSize / 2), windowPos.y + (borderSize / 2)), imgui.ImVec2(windowPos.x + mapData.childSize.x - (borderSize / 2), windowPos.y + mapData.childSize.y - (borderSize / 2)), false)
        fastmapRenderMap(drawList, scrollX, scrollY, windowPos, name)
        fastmapGangzones(drawList, scrollX, scrollY, windowPos, name)
        drawList:PopClipRect()
        drawList:PushClipRect(imgui.ImVec2(windowPos.x - borderSize, windowPos.y - borderSize), imgui.ImVec2(windowPos.x + mapData.childSize.x + borderSize, windowPos.y + mapData.childSize.y + borderSize), false)
        fastmapIcons(drawList, scrollX, scrollY, windowPos, name)
        fastmapCheckpoints(drawList, scrollX, scrollY, windowPos, name)
        fastmapVehicles(drawList, scrollX, scrollY, windowPos, name)
        fastmapPlayers(drawList, scrollX, scrollY, windowPos, name)
        fastmapCompass(drawList, scrollX, scrollY, windowPos, name)
        fastmapMainPlayer(drawList, mapX, mapY, scrollX, scrollY, windowPos, name)
        drawList:PopClipRect()

        if name == "MiniMap" then
            currentMapRotationEnabled = false
            currentMapRotationCenterX, currentMapRotationCenterY = nil, nil
        end

        imgui.SetCursorPos(childStartPos)
        local contentWidth = (baseSize[0] * mapData.zoom[0]) * (12 + 2 * mapOuterMarginSizeInTiles)
        imgui.Dummy(imgui.ImVec2(contentWidth, contentWidth))
    end
    imgui.EndChild()
    imgui.PopStyleVar()
end

-- Public surface: only the entry-facing wiring points (the entry's
-- renderFunctions table and the icon-size calls). Everything else in this
-- file is a module-local helper.
M.ICONS_ATLAS = ICONS_ATLAS
M.fastmapIconSizesUpdate = fastmapIconSizesUpdate
M.renderMap = renderMap
M.get3dMarker = get3dMarker
M.getCheckpoint = getCheckpoint

return M
