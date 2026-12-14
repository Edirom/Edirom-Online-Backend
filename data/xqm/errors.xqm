xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

 (:~
 : This module provides library functions for handling errors.
 : It defines the error codes used by the DTS API and maps them to JSON error
 : responses with the matching HTTP status code.
 :
 : @author Francesco Maccarini
 :)
module namespace errors = "http://www.edirom.de/xquery/errors";

(: IMPORTS ================================================================= :)

import module namespace roaster="http://e-editiones.org/roaster";

(: NAMESPACE DECLARATIONS ================================================== :)

(: VARIABLE DECLARATIONS =================================================== :)

(:
    Error codes for the DTS API
 :)
(:~
 : Raised when request parameters are missing, conflicting or invalid. Mapped to HTTP 400.
 :)
declare variable $errors:INVALID_PARAMETERS := QName("http://www.edirom.de/xquery/errors", "InvalidParametersError");

(:~
 : Raised when a citation tree definition is malformed or uses unsupported XPath. Mapped to HTTP 500.
 :)
declare variable $errors:INVALID_CITATION_TREE := QName("http://www.edirom.de/xquery/errors", "InvalidCitationTreeError");

(:~
 : Raised when the requested media type is not supported for the resource. Mapped to HTTP 415.
 :)
declare variable $errors:UNSUPPORTED_MEDIA_TYPE := QName("http://www.edirom.de/xquery/errors", "UnsupportedMediaTypeError");

(:~
 : Raised when the format of the requested document is not supported. Mapped to HTTP 404.
 :)
declare variable $errors:UNSUPPORTED_DOCUMENT_FORMAT := QName("http://www.edirom.de/xquery/errors", "UnsupportedDocumentFormatError");

(:~
 : Raised when a requested resource or citable unit does not exist. Mapped to HTTP 404.
 :)
declare variable $errors:NOT_FOUND := QName("http://www.edirom.de/xquery/errors", "NotFoundError");

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Builds a JSON error response for a caught error.
 : Known error codes are mapped to a specific HTTP status and error name;
 : any other code results in a 500 response containing the code and description.
 :
 : @param $errCode The QName of the caught error, typically one of the `$errors:*` codes
 : @param $errDescription The error description used as the response message
 : @return A roaster response with a JSON body containing the keys "error" and "message"
 :)
declare function errors:sendResponse ($errCode as xs:QName, $errDescription as xs:string) {
    switch($errCode)
        case $errors:INVALID_PARAMETERS return
            roaster:response(400, "application/json", map {
                "error": "InvalidParameters",
                "message": $errDescription
            })
        case $errors:INVALID_CITATION_TREE return
            roaster:response(500, "application/json", map {
                "error": "InvalidCitationTree",
                "message": $errDescription
            })
        case $errors:UNSUPPORTED_MEDIA_TYPE return
            roaster:response(415, "application/json", map {
                "error": "UnsupportedMediaType",
                "message": $errDescription
            })
        case $errors:UNSUPPORTED_DOCUMENT_FORMAT return
            roaster:response(404, "application/json", map {
                "error": "UnsupportedDocumentFormat",
                "message": $errDescription
            })
        case $errors:NOT_FOUND return
            roaster:response(404, "application/json", map {
                "error": "NotFound",
                "message": $errDescription
            })
        default return
            roaster:response(500, "application/json", map {
                "error": "InternalServerError",
                "message": $errCode || ": " || $errDescription
            })
};