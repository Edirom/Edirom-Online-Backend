xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
: Returns the URI of the first found Edition.
:
: If the given URI resolves to an Edition, that Edition's URI is returned.
: Otherwise the URI of the first Edition found in the database is used as fallback.
:
: Request parameters:
: - uri: URI used to look up an Edition (optional)
:
: @return The Edition URI as plain text
: @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
:)

(: IMPORTS ================================================================= :)

import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:media-type "text/plain";
declare option output:method "text";

(: QUERY BODY ============================================================== :)

let $uri := request:get-parameter('uri', '')
return
    if (edition:getEditionURI($uri))
    then edition:getEditionURI($uri)
    else edition:findEditionUris()[1]