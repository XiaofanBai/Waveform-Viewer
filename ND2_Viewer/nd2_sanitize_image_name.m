function safeName = nd2_sanitize_image_name(requestedName, fallbackName)
%ND2_SANITIZE_IMAGE_NAME Convert a user label into a Windows-safe file stem.

arguments
    requestedName (1, 1) string
    fallbackName (1, 1) string = "AP_output"
end

safeName = cleanName(requestedName);
if strlength(safeName) == 0
    safeName = cleanName(fallbackName);
end
if strlength(safeName) == 0
    safeName = "AP_output";
end

if ~isempty(regexpi(char(safeName), ...
        '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$', 'once'))
    safeName = "_" + safeName;
end

if strlength(safeName) > 120
    safeName = extractBetween(safeName, 1, 120);
end
end

function value = cleanName(value)
if ismissing(value)
    value = "";
    return
end
value = strip(value);
value = regexprep(value, '(?i)\.(fig|png)$', '');
value = regexprep(value, '[<>:"/\\|?*]+', '_');
value = regexprep(value, '[\s.]+$', '');
value = strip(value);
end
